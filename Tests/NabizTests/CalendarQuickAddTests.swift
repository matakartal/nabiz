// Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
import Foundation
import Testing
@testable import Nabiz

/// Komuta's quick add: an event typed as a sentence in Turkish or English.
@Suite("Calendar quick add")
struct CalendarQuickAddTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .current
        calendar.firstWeekday = 2
        return calendar
    }

    /// Monday 30 November 2026, 10:03.
    private var now: Date { date(11, 30, 10, 3) }

    private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) ?? Date()
    }

    private func parse(_ text: String, turkish: Bool = true) -> CalendarQuickAdd {
        CalendarQuickAdd.parse(text, now: now, calendar: calendar, turkish: turkish)
    }

    private func when(_ text: String, turkish: Bool = true) -> (start: Date, end: Date, allDay: Bool) {
        parse(text, turkish: turkish).interval(base: now, calendar: calendar)
    }

    @Test func turkishSentenceWithTimeAndLength() {
        let quick = parse("yarın 15:00 Ali ile kahve 1 saat")
        #expect(quick.title == "Ali ile kahve")
        let span = quick.interval(base: now, calendar: calendar)
        #expect(span.start == date(12, 1, 15) && span.end == date(12, 1, 16) && !span.allDay)
    }

    @Test func weekdayWithARange() {
        let quick = parse("cuma 10-11 standup")
        #expect(quick.title == "Standup")
        let span = quick.interval(base: now, calendar: calendar)
        #expect(span.start == date(12, 4, 10) && span.end == date(12, 4, 11))
    }

    @Test func englishLunchTomorrowAtOne() {
        let quick = parse("lunch tomorrow at 1", turkish: false)
        #expect(quick.title == "Lunch")
        let span = quick.interval(base: now, calendar: calendar)
        // A bare 1 is one in the afternoon; an hour long by default.
        #expect(span.start == date(12, 1, 13) && span.end == date(12, 1, 14))
    }

    @Test func turkishEndingsOnTimesAndDays() {
        #expect(when("Cuma'ya saat 3'te diş hekimi").start == date(12, 4, 15))
        #expect(parse("Cuma'ya saat 3'te diş hekimi").title == "Diş hekimi")
        #expect(when("perşembe 9.30'da kahvaltı").start == date(12, 3, 9, 30))
        #expect(when("çarşamba 14'te sunum").start == date(12, 2, 14))
    }

    @Test func turkishWithoutTurkishLetters() {
        #expect(when("carsamba 14:00 sunum").start == date(12, 2, 14))
        #expect(when("yarin 9:00 spor").start == date(12, 1, 9))
    }

    @Test func aDayWithoutATimeIsAllDay() {
        let span = when("5 aralık bayram")
        #expect(span.allDay && span.start == date(12, 5) && span.end == date(12, 6))
        #expect(parse("5 aralık bayram").title == "Bayram")
        #expect(when("tüm gün yarın konferans").allDay)
    }

    @Test func monthNamesAndNumbers() {
        #expect(when("dec 24 at 7pm dinner", turkish: false).start == date(12, 24, 19))
        #expect(when("15 Ocak 10:00 vergi").start == date(1, 15, 10, year: 2027))
        #expect(when("5.12 14:00 toplantı").start == date(12, 5, 14))
        #expect(when("5/12 14:00 toplantı").start == date(12, 5, 14))
        #expect(when("12/5 2pm review", turkish: false).start == date(12, 5, 14))
        // A day already gone this year is next year's.
        #expect(when("3 kasım doğum günü").start == date(11, 3, year: 2027))
    }

    @Test func rangesInManyForms() {
        let pm = when("3-4pm call", turkish: false)
        #expect(pm.start == date(11, 30, 15) && pm.end == date(11, 30, 16))
        let turkish = when("bugün 10'dan 12'ye kadar atölye")
        #expect(turkish.start == date(11, 30, 10) && turkish.end == date(11, 30, 12))
        let words = when("from 9 to 11:30 workshop", turkish: false)
        #expect(words.start == date(11, 30, 9) && words.end == date(11, 30, 11, 30))
        let clocks = when("yarın 15:00–16:30 demo")
        #expect(clocks.start == date(12, 1, 15) && clocks.end == date(12, 1, 16, 30))
    }

    @Test func lengthsInManyForms() {
        #expect(parse("toplantı 1,5 saat").minutes == 90)
        #expect(parse("yarım saat yürüyüş").minutes == 30)
        #expect(parse("call for 45 min", turkish: false).minutes == 45)
        #expect(parse("review 1h30", turkish: false).minutes == 90)
        #expect(parse("ders 1 saat 15 dk").minutes == 75)
        #expect(parse("sync an hour", turkish: false).minutes == 60)
        // A length alone keeps the time the add started at.
        let span = when("yarın 1 saat okuma")
        #expect(span.start == date(12, 1, 10, 3) && span.end == date(12, 1, 11, 3) && !span.allDay)
    }

    @Test func partsOfTheDay() {
        #expect(when("akşam 8 sinema").start == date(11, 30, 20))
        #expect(when("yarın sabah koşu").start == date(12, 1, 9))
        // Dinner is a title, not "evening".
        #expect(parse("yarın akşam yemeği 19:30").title == "Akşam yemeği")
        #expect(when("yarın akşam yemeği 19:30").start == date(12, 1, 19, 30))
        #expect(when("dinner tonight", turkish: false).start == date(11, 30, 20))
        #expect(parse("öğle yemeği yarın 12:30").title == "Öğle yemeği")
    }

    @Test func relativeDaysAndMoments() {
        #expect(when("3 gün sonra 10:00 kontrol").start == date(12, 3, 10))
        #expect(when("haftaya salı 11:00 sprint").start == date(12, 8, 11))
        #expect(when("next friday 4pm drinks", turkish: false).start == date(12, 11, 16))
        #expect(when("yarından sonra 10:00 uçuş").start == date(12, 2, 10))
        #expect(when("next week planning", turkish: false).start == date(12, 7))
        // "In 2 hours" from 10:03 is 12:05.
        #expect(when("in 2 hours stretch", turkish: false).start == date(11, 30, 12, 5))
        #expect(parse("in 2 hours stretch", turkish: false).title == "Stretch")
        // Today's weekday is today.
        #expect(when("pazartesi 18:00 yoga").start == date(11, 30, 18))
    }

    @Test func placeAndCalendar() {
        let quick = parse("yarın 13:00 öğle yemeği @Kadıköy #aile")
        #expect(quick.location == "Kadıköy" && quick.calendar == "aile")
        #expect(quick.title == "Öğle yemeği")
        // "@" takes the words after it, up to the next thing it understood.
        let room = parse("cuma 10-11 standup @Oda 3 #ekip")
        #expect(room.location == "Oda 3" && room.title == "Standup" && room.calendar == "ekip")
        let english = parse("coffee with Sam tomorrow at 9am at Blue Bottle", turkish: false)
        #expect(english.location == "Blue Bottle")
        #expect(english.title == "Coffee with Sam")
        #expect(english.interval(base: now, calendar: calendar).start == date(12, 1, 9))
    }

    @Test func wordsThatOnlyLookLikeDatesStayInTheTitle() {
        #expect(parse("1:1 with Ayşe", turkish: false).title == "1:1 with Ayşe")
        #expect(parse("pazarlama toplantısı").title == "Pazarlama toplantısı")
        #expect(parse("pazarlama toplantısı").day == nil)
        #expect(parse("Salim ile görüşme").day == nil)
        #expect(parse("kasa sayımı").day == nil)
        let plain = parse("Kitap kulübü")
        #expect(plain.title == "Kitap kulübü" && !plain.understood)
        // With nothing said, the time the add started at and an hour.
        let span = plain.interval(base: date(12, 2, 14), calendar: calendar)
        #expect(span.start == date(12, 2, 14) && span.end == date(12, 2, 15))
    }

    @Test func endBeforeStartRunsPastNoonOrMidnight() {
        let lunch = when("10-1 offsite", turkish: false)
        #expect(lunch.start == date(11, 30, 10) && lunch.end == date(11, 30, 13))
        let late = when("yarın 22:00-01:00 parti")
        #expect(late.start == date(12, 1, 22) && late.end == date(12, 2, 1))
    }

    @Test func dottedTimeAfterSaatIsATime() {
        #expect(when("saat 14.10 toplantı").start == date(11, 30, 14, 10))
        #expect(when("yarın 9.10'da standup").start == date(12, 1, 9, 10))
        // Alone, "5.12" is still 5 December.
        #expect(when("5.12 doğum günü").allDay)
    }

    @Test func dottedMeridiem() {
        let span = when("dinner tomorrow at 9 p.m.", turkish: false)
        #expect(span.start == date(12, 1, 21))
        #expect(parse("dinner tomorrow at 9 p.m.", turkish: false).title == "Dinner")
    }

    @Test func nightMeansSmallHours() {
        #expect(when("yarın gece 2'de sunucu bakımı").start == date(12, 1, 2))
        #expect(when("yarın gece 11'de film").start == date(12, 1, 23))
    }

    @Test func daylightSavingDayKeepsTheClockTime() {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let base = berlin.date(from: DateComponents(year: 2027, month: 3, day: 27, hour: 9))!
        let quick = CalendarQuickAdd.parse("yarın 10:00 toplantı", now: base, calendar: berlin, turkish: true)
        let start = quick.interval(base: base, calendar: berlin).start
        #expect(berlin.component(.hour, from: start) == 10 && berlin.component(.day, from: start) == 28)
    }

    @Test func aTimeAlreadyOverMeansTomorrow() {
        // It is 10:03: 8:00 is over, so tomorrow; 10:00–13:00 is still on, so today.
        #expect(when("8:00 koşu").start == date(12, 1, 8))
        #expect(when("10-13 öğle").start == date(11, 30, 10))
        #expect(when("gece 2'de yedek").start == date(12, 1, 2))
    }
}
