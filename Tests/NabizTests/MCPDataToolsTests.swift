// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// What Nabız's own chat reads of the user's data: only the chat gets it, answers fit what the AI can take, and
/// nothing a company keeps is left out.
@MainActor
@Suite("MCP data tools", .serialized)
struct MCPDataToolsTests {
    private func object(_ text: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]) ?? [:]
    }

    @Test func onlyTheChatGetsThem() async throws {
        let names = Set(MCPTools.dataTools.map(\.name))
        #expect(MCPTools.dataTools.allSatisfy { $0.group == .personal && $0.readOnly && !$0.destructive })
        // Every one is on the chat's list, so Claude and Codex are allowed to call it.
        #expect(names.isSubset(of: Set(MCPTools.chatNames)), "not in chatNames: \(names.subtracting(MCPTools.chatNames))")
        // Other AI apps never see them, whatever Settings → MCP says, and can't call them by name either.
        #expect(MCPTools.available.allSatisfy { $0.group != .personal })
        let data = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": "tools/call",
                                                                "params": ["name": "companies", "arguments": [:]]])
        let reply = await MCPProtocol.handle(data, scope: .apps).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        #expect((reply?["error"] as? [String: Any])?["code"] as? Int == -32602)
        // Each chat tool has a name only once, and says what the chat shows while it reads.
        #expect(Set(MCPTools.chatNames).count == MCPTools.chatNames.count)
        #expect(MCPTools.readingLabel("companies") != MCPTools.readingLabel(nil))
    }

    @Test func longAnswersAreCutToFit() {
        let notes = (0..<2_000).map { ["n": $0, "text": String(repeating: "word ", count: 20)] as [String: Any] }
        let text = MCPTools.fit(["notes": notes, "title": "x"], budget: 10_000)
        #expect(text.count <= 10_000)
        let result = object(text)
        let kept = result["notes"] as? [Any] ?? []
        // The first items stay, in order, and the last line says how many more there are.
        #expect((kept.first as? [String: Any])?["n"] as? Int == 0)
        #expect((kept.last as? String)?.contains("more not shown") == true)
        #expect(result["title"] as? String == "x")
        // One very long text keeps its start.
        let long = MCPTools.fit(["text": String(repeating: "a", count: 100_000)], budget: 5_000)
        #expect(long.count <= 5_000 && long.contains("[cut:"))
        // Small answers come back whole.
        #expect(MCPTools.fit(["a": 1]) == #"{"a":1}"#)
    }

    @Test func numbersReadAsWritten() {
        #expect(MCPTools.json(["a": MCPTools.decimals(12.300000000000001, 2), "b": MCPTools.decimals(0.1 + 0.2, 2)]) == #"{"a":12.3,"b":0.3}"#)
        #expect(MCPTools.json(["a": MCPTools.decimals(.nan, 2)]) == #"{"a":0}"#)
    }

    @Test func savedDataLosesOnlyNoise() {
        var company = Company(name: "Acme")
        company.people = [CompanyPerson(name: "Ayşe", role: "", phone: "555", email: "")]
        let tree = MCPTools.pruned(MCPTools.plain(company)) as? [String: Any] ?? [:]
        // The company's own id stays; ids inside, empty texts and empty lists go.
        #expect(tree["id"] as? String == company.id.uuidString)
        let person = (tree["people"] as? [[String: Any]])?.first ?? [:]
        #expect(person["name"] as? String == "Ayşe" && person["phone"] as? String == "555")
        #expect(person["id"] == nil && person["role"] == nil && person["email"] == nil)
        #expect(tree["links"] == nil && tree["notes"] == nil)
        // Dates are the Mac's local time with its offset, never UTC the AI has to convert.
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let local = MCPTools.local(date)
        #expect(ISO8601DateFormatter().date(from: local) == date)
        #expect(TimeZone.current.secondsFromGMT(for: date) == 0 || !local.hasSuffix("Z"))
    }

    @Test func everyTextACompanyKeepsIsSearchable() {
        let tree: [String: Any] = [
            "name": "Acme", "details": ["taxNumber": "123"],
            "products": [["name": "App", "notes": "launch in May"]],
        ]
        let leaves = MCPTools.leaves(tree)
        #expect(leaves.contains { $0.path == "details.taxNumber" && $0.text == "123" && $0.product == nil })
        #expect(leaves.contains { $0.path == "products.notes" && $0.text == "launch in May" && $0.product == "App" })
    }

    @Test func openWorkComesFirstSoonestFirst() {
        let tree: [String: Any] = [
            "tasks": [["title": "done", "done": "2026-11-20T10:00:00+03:00"], ["title": "later", "due": "2026-12-10T09:00:00+03:00"],
                      ["title": "undated"], ["title": "soon", "due": "2026-12-01T09:00:00+03:00"]],
            "products": [["name": "App", "tasks": [["title": "ship", "due": "2026-12-05T09:00:00+03:00", "stage": "doing"]]]],
        ]
        let work = MCPTools.openWork(tree, company: "Acme")
        #expect(work.map { $0["title"] as? String } == ["soon", "ship", "later", "undated"])
        #expect(work[1]["product"] as? String == "App" && work[1]["stage"] as? String == "doing")
        let ordered = MCPTools.ordered(tree)
        #expect(((ordered["tasks"] as? [[String: Any]]) ?? []).map { $0["title"] as? String } == ["soon", "later", "undated", "done"])
    }

    @Test func settingsKeepSecretsOut() {
        #expect(!MCPTools.readable("githubToken") && !MCPTools.readable("aiInstructions") && MCPTools.readable("pomodoroWork"))
        #expect(MCPTools.settingValue("sk-ant-api03-abcdefghijklmnop1234567890") == nil)
        #expect(MCPTools.settingValue(Data()) == nil)
        #expect(MCPTools.settingValue("system") as? String == "system")
        #expect((MCPTools.settingValue(NSNumber(value: 25)) as? NSNumber)?.intValue == 25)
    }

    @Test func aCompanyIsReadInFull() async throws {
        // Never the user's own companies: nothing is read from or written to disk.
        CompanyStore.persists = false
        let store = CompanyStore.shared
        let company = store.add("Zebra Test Ltd")
        defer { store.remove(company.id) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-docs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        FileManager.default.createFile(atPath: folder.appendingPathComponent("lease.pdf").path, contents: Data("x".utf8))
        store.change(company.id) { item in
            item.details.taxNumber = "9876543210"
            item.tasks = [CompanyTask(title: "File the VAT return", due: Date().addingTimeInterval(86_400))]
            item.decisions = [CompanyDecision(date: Date(), text: "Move to the new office")]
            item.documents = folder.path
            item.expiries = ["lease.pdf": Date().addingTimeInterval(10 * 86_400)]
        }
        let product = store.addProduct("Zebra App", to: company.id)
        store.changeProduct(product.id, in: company.id) { $0.website = "https://zebra.example" }

        let tool = try #require(MCPTools.dataTools.first { $0.name == "companies" })
        let list = object(try await tool.run([:]))
        let entry = ((list["companies"] as? [[String: Any]]) ?? []).first { $0["name"] as? String == "Zebra Test Ltd" }
        #expect(entry?["open_work"] as? Int == 1)

        let detail = object(try await tool.run(["name": "zebra test"]))
        #expect((detail["details"] as? [String: Any])?["taxNumber"] as? String == "9876543210")
        #expect(((detail["tasks"] as? [[String: Any]]) ?? []).first?["title"] as? String == "File the VAT return")
        #expect(((detail["decisions"] as? [[String: Any]]) ?? []).first?["text"] as? String == "Move to the new office")
        let files = (detail["documents_in_folder"] as? [[String: Any]]) ?? []
        #expect(files.first?["name"] as? String == "lease.pdf" && files.first?["expires"] != nil)
        #expect(((detail["products"] as? [[String: Any]]) ?? []).first?["website"] as? String == "https://zebra.example")

        // A product by its own name, with the company it belongs to.
        let app = object(try await tool.run(["name": "Zebra App"]))
        #expect(app["company"] as? String == "Zebra Test Ltd" && app["website"] as? String == "https://zebra.example")
        await #expect(throws: MCPToolError.self) { try await tool.run(["name": "No Such Company Qwerty"]) }
    }
}
