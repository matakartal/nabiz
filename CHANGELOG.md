# Changelog

## 1.20.0

- **Trim a video:** with a video in the tools, type the part to keep, like `0:10-0:45`, `-0:30` (the first 30
  seconds) or `1:00-` (from a minute to the end), with or without `trim`. It's copied into a new file next to the
  original without being written again, so nothing is lost and it takes seconds; it stays turned the right way and
  keeps its date and place.
- **Sign and send a PDF:** "Sign and send" in the PDF tools puts the signature you drew once in the editor at the
  bottom right of the last page (turned and cropped pages too), saves a new PDF next to the original, makes it
  smaller if it's over 10 MB and opens a new e-mail with it attached. "Sign" only saves it and shows it in Finder.
  No signature yet: the editor opens on the file so you can draw it once.
- **Saving big PDFs no longer freezes the window:** the PDF editor and the page grid save in the background, with
  "Saving… page 3 of 120" over the page; meanwhile nothing can be changed, and closing the window waits for the file
  to be written. Blacking out on a poster-sized page no longer fails or saves the page blank, and typing in the
  launcher no longer opens the copied PDF again on every key.
- **Rename many files at once** from the file tools: `rename Holiday ###` numbers them (Holiday 001, 002…),
  `rename date` names photos by when they were taken (2026-12-09 14.30.05), `rename IMG_=>Holiday ` swaps words in
  the name, and `rename lower`, `upper` or `title` changes the letters (the Turkish way when Nabız is in Turkish;
  `adlandır` works too). The row shows the first new names before you press Return, extensions stay, no file is
  ever written over (a taken name gets " 2"), and one Undo puts every name back.

- **Fixes:** clicking a notification opens only what it's about (Komuta or the panel no longer open on top);
  Nabız opens once, even with another copy or the login item starting it together, and "Open at login" points at
  the copy in Applications. The PDF editor keeps a retyped line, a picture or a signature upright on turned pages,
  saves a dragged line where it was dragged and never saves over the original; damaged PDFs don't crash it and big
  ones open much faster. `2 - 4` picks pages 2 to 4, links inside a PDF keep working after picking, merging or
  arranging pages, a cleaned link keeps its meaning, Windows line breaks count as lines, a turned phone video made
  smaller stays in place, more pasted hash shapes are checked and a 2FA key split over two lines works.

## 1.19.0

- **Edit a PDF:** "Edit the PDF…" (first in the PDF tools) opens it to change: click a line of its own text and
  retype it (in a matching font; the old words are taken out of the page, so they can't be found or copied any
  more), add text, highlight, underline, strike out, draw, add rectangles, ovals, arrows and notes, place a picture or
  your signature (drawn once, kept for next time), black out areas for good, and fill in forms. Everything can be
  moved, resized, deleted and undone; it saves a new PDF next to the original, and highlights, drawings and notes
  stay changeable in Preview. A changed line keeps the file's own font, size and place (even when PDFKit only
  names a stand-in), the old words are taken out even when they sit in a drawing the page reuses (Word, Chrome and
  most invoice makers write them so), and nothing is painted over them. PDFs open in the editor from Finder's
  "Open With → Nabız" too.
- **Text tools in the launcher:** type `json` to check the copied JSON (it says the line and column where it breaks),
  format it, make it one line, flatten it or get a TypeScript type; `json $.user.name` picks one value out. `regex`
  tests a pattern on the copied text with its matches and groups, and `regex s/old/new/g` replaces. A pasted link
  with parameters is taken apart, and a clean copy without tracking (utm, fbclid, YouTube's si…) is one tap away.
  `diff` compares the last two texts you copied, line by line; two JSONs are compared by content. Everything stays
  on your Mac.
- **PDF and picture tools:** right-click PDFs or pictures in Finder → Services → **Edit with Nabız** (or copy them
  and type `pdf` in the launcher, ⌘K on a file, or the file shelf's menu). PDFs: merge (pictures too), make smaller,
  split, keep or remove pages by typing `2-4, last`, reverse, rotate, copy or save the text, pages to PNG, add or
  remove a password, remove the author and other hidden details. Pictures: make smaller, convert to JPEG, PNG, HEIC,
  AVIF or TIFF, resize (`50%`, `1200`, `800x600`), remove the location and camera details without losing quality,
  rotate without saving again, cut out the background, copy the text in it, make an app icon (.icns, favicon) or one
  PDF. Each makes a new file next to the original, never over it, and shows it in Finder. Nothing is uploaded.
- **More picture tools:** **Make smaller** keeps screenshots sharp (a PNG of few colours, often a quarter of the
  size, instead of a JPEG with smudged letters). Type `500kb` or `2mb` to get under that size (quality first, then
  the size only if needed). Join pictures one under the other or side by side, hide the faces in a photo (in blocks
  that can't be undone), copy its main colours as hex, add a slanted watermark over the whole picture
  (`watermark DRAFT`), or open it in the screenshot editor to crop, draw and black out. Pictures open there from
  Finder's "Open With → Nabız" too.
- **Video tools:** Edit with Nabız on a video: **Make smaller** (an MP4 that opens everywhere, full HD at most; a
  400 MB screen recording came out at 31 MB looking the same), type `25mb` to get it under a size for e-mail,
  Discord or WhatsApp (the picture gets smaller only when needed), **Make a GIF** (looping, the first 30 seconds at
  most), save its sound as M4A, or remove the sound without touching the picture. The menu bar shows how far along it
  is.
- **Check a download:** every file now has **Copy the SHA-256** (MD5, SHA-1 and SHA-512 when typed). Paste or copy the
  hash a website gives and the tools say whether the file matches it.
- **2FA codes:** type `2fa` and a site's setup key (or paste its `otpauth://` link, or type `2fa` with the key
  copied) for the code of the moment. **Read the QR code** in the picture tools copies what a QR code holds, and the
  code itself for a 2FA setup. The key is used and forgotten, never kept.
- **Arrange PDF pages:** a window with every page as a picture: drag to reorder (several at once), rotate or delete
  only the pages you pick, duplicate, drop in more PDFs or pictures, undo, then save as a new PDF or save only the
  selected pages. Asks before closing with changes.
- **More PDF tools:** scanned PDFs can be read and copied, and **Make it searchable** adds an invisible text layer
  so you can search and select their words in Preview; page numbers (`1 / 12`); a watermark typed as
  `watermark DRAFT`; split every few pages (`every 5`); two levels of making smaller (to print, or for e-mail);
  remove printing and copying restrictions; flatten filled-in forms and notes. Merged PDFs get a bookmark per file
  and keep each file's own bookmarks; picking pages and unlocking keep them too; links and form fields survive page
  numbers and watermarks.

## 1.18.0

- **Homebrew in one tap:** the panel (and Komuta's Developer page) lists the packages with a newer version; Update
  one, or Update all, without opening Terminal. It works in the background and tells you when it's done; any that
  need a password open in Terminal. Pinned packages and Nabız itself are skipped. Settings → Developer can look for
  new versions once a day (off by default) or now.
- **AI answers that read right:** headings keep their own "#", code inside a list item copies without the list's
  spaces, a code block can hold another one, nested lists sit at the right depth, an escaped "|" stays in its table
  cell, and long answers no longer slow down as they stream.
- **AI chat keeps what you write:** a message being edited is saved until you send or cancel it; a message the chat
  can't take right now goes back in the box (or stays queued) instead of disappearing; only a real paste becomes a
  "Pasted text" card; removing a picture card no longer deletes a picture the chat still shows; deleting a chat stops
  its side chat and clears its queue.
- **Summaries stay honest:** after you edit or regenerate a message a summary covered, the AI no longer gets the old
  summary (or the summary and the whole chat twice); side chats use the same rule.
- **Clearer AI errors:** limits say when they reset, no connection and busy servers have their own message, "too
  long" points to Summarize and continue, Gemini without a sign-in asks for one, and Apple's model on macOS 27 says
  what went wrong in plain words. A chat with Apple's model no longer stops with "too long" after a few turns.
- **Finding the AI apps:** Codex, Claude or Gemini installed with nvm or npm are found; a question asked right after
  launch is no longer dropped, and a scripture question no longer falls back to Apple's model too early. A Codex
  answer that got through after a brief reconnect is no longer marked as cut off.
- **AI limits and Claude Code totals:** a resumed or forked session is no longer counted twice (about 3% too high
  before); a window that has reset since the last reading no longer shows the old number in red; Codex's per-model
  caps carry the model's name and no longer count as the account being full; the chat's limits button shows "left"
  or "used" as set in Settings and refreshes when opened.
- **Claude Code totals count every reply once:** a subagent that repeats its parent's replies, or a session moved
  to another project folder, no longer adds the same reply twice.
- **⌘1…⌘9 in the AI chat** go down the sidebar as you see it: pinned, open folders, then the rest by date or AI;
  folded parts are skipped.
- Find in chat and ⌘K search read Turkish letters ("kapı" finds "KAPI") and no longer lag with a long history; a big
  PDF no longer freezes the chat window while it's read; copied text keeps the 400 KB limit; Turkish says "Codex'e
  sor" and "Gemini'ye sor"; dictation can't open two microphones; Reduce Motion fades chat messages instead of
  sliding them.

## 1.17.2

- **"New in this version" is back in the panel:** the card hadn't been written since 1.15, so it stayed away after
  that one was closed. It now shows what came since (Komuta, reading with marks, to-dos with days and times, smarter
  notifications), and a release can't go out with an old card again.
- **One switch for every notification:** Settings → General → Notifications turns all of Nabız's notifications off,
  reminders included, and sets them again when it comes back on.
- **Calculator:** "5 km + 3 mi" converts and adds (9.83 km), and "12 in cm" reads inches.
- **Quick add:** a time that is already over today ("15:00" typed at 16:00, "gece 2'de") goes on tomorrow.
- **AI chat:** cancelling an edit while an answer writes no longer loses your messages; Apple's model keeps a long
  request's instruction and the last message of a long chat; "Summarize and continue" can't be crossed by a send or
  Write again; deleting a chat removes every Claude session it used; history that can't be read at launch is never
  written over; Codex's default model is read from the right line of its config; and an error code inside an id is
  no longer mistaken for "not signed in".
- **Launcher:** "?" while filling in a value no longer switches to AI; the last search's files don't show for the new
  one; a message queued for one AI chat goes to that chat; folding a section in one list doesn't hide it in another;
  ">" finds the same commands as a normal search; Help isn't listed twice; Turkish İ and I match in keywords and
  aliases; and a link that can't search isn't offered as a search.
- Screen recording edits are saved in order, so the last edit before closing is kept; Help search finds words in
  both languages.
- **A more useful Help window:** search finds everything in it, the start page's cards and tips too, grouped by
  tab, and a search with no answer offers the launcher or the AI. Shortcuts show the keys you set and say "off" for
  the ones turned off instead of listing keys that do nothing; screen recording, the screenshot modes and centering
  a window are listed now, and the AI chat's shortcuts are rows in their own group instead of one long paragraph.
  Screen recording and Pomodoro have cards on the start page, ⌘F jumps to the search and ⎋ clears it.
- **Developer clean-up checks again before it deletes:** a Rust cache that started building after the scan, a
  simulator opened since, or a project cloned again since is left alone; chats of a project on an unplugged disk no
  longer count as a deleted project's; Playwright keeps the browser builds an installed version still needs; a folder
  named Logs or SourcePackages goes only when Xcode made it; a repository and its worktrees are scanned once instead
  of listing the same items twice; a scan that finishes after a clean-up no longer brings the cleaned items back; and
  the Xcode tile waits for a running build and says what it really freed.
- **Quick add reads times right:** "saat 14.10" and "9.10'da" are times, not dates; "9 p.m." works; "gece 2'de" is
  2 at night, not 2 in the afternoon; and times stay put on daylight-saving days.
- **Calculator:** "0.125" is never read as 125, different units or currencies aren't added as plain numbers
  ("5 km + 3 mi" gives no answer instead of a wrong one), and "10x5" no longer shows hex and binary rows.
- **Screen recording:** starting a new recording while the last one is still starting or saving is refused instead
  of mixing the two up; "Discard and record again" after an AI app's recording records the same thing; cutting a
  caption keeps what was already cut and the speed-ups around it; and an edit made while playing no longer jumps
  back to the start.
- To-do reminders keep their own notification, so one is never replaced by another to-do's.

- **Notifications that make sense:** clicking one opens what it's about (the meeting's link, the downloaded file,
  the habits, reading or weekly page, the overview), and a to-do's Done and In an hour buttons work from the first
  one on. Memory and CPU alerts come at most once an hour and a nearly full disk once a day, even when the value
  hovers at its line or Nabız restarts. An AI limit warns once a window instead of up to four times, and its "reset"
  comes only after it had nearly run out. Routine scheduled tasks work quietly (only reminders notify), timers and
  Pomodoro chime once instead of twice and keep one notification instead of a pile, a failed download says so, and
  Claude Code doesn't notify about a session whose window is in front. The first notification is no longer lost to
  the permission question, the liquidation warning works with its own switch alone, the habit reminder doesn't depend
  on habits showing in the panel nor name the reading twice, and the reading reminder is set again every day.

## 1.17.1

- **Lighter still:** a closed Komuta window no longer keeps redrawing in the background (it opens again on the page
  you left), notes are saved without holding up typing, the launcher's typing hint redraws only when a letter changes,
  and pictures in notes load in the background at the size a note shows them, with a limit on how many stay in memory.

## 1.17.0

- **A line of verses beside the page:** while reading a chapter or today's reading, a thin line for each verse runs
  down the page's left edge in place of the scroll bar; the verses in the window are bright (the one at the top
  longest) and move along as you scroll, marked or bookmarked ones are in the accent. Point at it to see the verse's
  name, click or drag along it to go there.
- **No more Keychain password again and again:** Nabız reads Claude Code's sign-in through macOS's own security tool,
  so the "Always Allow" no longer goes away each time Claude Code renews its sign-in. A refused prompt isn't asked
  again for half an hour.
- **Reading keeps your place:** scrolling now counts as where you left off, a chapter opens there rather than at a
  verse once clicked on the rail, and a mark, note or bookmark made just before quitting is kept. Going back or
  forward lets go of the selection, so a mark can't land in the wrong book.
- **Nothing outside can freeze Nabız:** an AI app that stops reading, a script that leaves something running in the
  background, a CLI that leaves a helper behind, a slow login shell or emptying a full Trash no longer hold the app
  up; Stop in the AI chat stops at once, and a relaunch waits until Nabız has really quit.
- **Settings lists are safer:** a saved list (scheduled tasks, price alerts, habits, snippets, quicklinks, AI
  commands, layouts) with one entry this version can't read keeps the rest instead of starting empty.
- **Fixes:** the calendar left on today moves on to the new day; a to-do dated in non-Latin digits no longer stops
  the app.
- **Lighter in the background:** fewer wake-ups and redraws while Nabız sits there (settings, AI limits, the
  calendar, to-dos), and a streaming AI answer with code costs far less.

## 1.16.0

- **Grok in the chat answers instead of stopping:** it no longer tries to look things up (and stop with "max turns
  reached"); it runs with no tools and none of your own Grok or Claude setup (MCP servers, plugins, hooks), signed in
  as you.
- **Tools in Komuta:** a "Tools" row in the sidebar, under To-dos, opens every tool from the menu bar's grid in groups
  (focus and time, screen, text, the Mac, developer) with what each does and its choices under it; the sidebar's
  search finds and runs tools too. The overview has a row of quick tools under the day's brief (Pomodoro, Keep awake,
  Screenshot, Clipboard, a note, the AI chat, Calculator, Dark mode): one click runs each, and one that is on shows
  its time left.
- **Habits move into Health:** Komuta's Health page shows your habits, each with its year of days, beside screen
  time, sleep, water and weight; the sidebar shows how many are done today beside Health.
- **Komuta, one window for everything:** your day, your Mac, your companies and the AI chat in one window on the
  same shell as Settings. The overview opens with four numbers (the Mac, habits, today's calendar, your companies),
  "Needs you" with its one-tap fixes, and life, companies, the Mac, money, AI and projects side by side — as many
  columns as the window holds. Open it from the panel's four-squares button, the menu bar icon's right-click menu,
  "komuta" in the launcher, the Dock icon, or on its own each morning (Settings → Komuta).
- **Habits, reading, history and the AI chat move into Komuta:** each is a page now instead of a window of its own.
  Reading and the chat keep their list (chapters, chats) in a column beside the page; the panel, the launcher, the
  chat shortcut and notifications open the right page.
- **Reading remembers where you were:** each book and today's reading open on the verse you left off at, and
  "Where you left off" in the reading column goes back to it; a larger text size or the Arabic keeps you on the same
  verse, and the open chapter stays in sight in the list.
- **Mark what you read:** select a verse (click its number, ⇧ for a range) or any words and paint them in one of four
  colours, underline them, add a note or a bookmark from the bar under the page, the right-click menu, ⌘Y, ⌘U or ⌘D.
  The bar says what is selected and shows what it already has; pressing a lit button takes it off. Notes sit under
  their verse, and "My notes" gathers every mark, note and bookmark (searchable, copied as Markdown, sent to Nabız
  Notes, kept in backups). Type "2:255", "Bakara 255" or "Matta 5:9" in the search to go straight to a verse.
- **Talk it over with the AI:** the AI chat opens on the right of the page to explain a passage, give its context, go
  through it word by word, find related verses or answer your own question; at the end of today's reading it can sum
  it up or ask you three questions to think about. Your words and notes go with the passage; it answers even-handedly
  and gives no religious rulings.
- **Reading, more comfortable:** a book typeface and roomier lines in the Aa menu, a focus mode with just the page,
  and how far you are in a chapter.
- **AI limits beside the chat:** a gauge at the chat's top right shows your fullest limit (orange from 80%); a click
  or ⌥⌘U opens every account's limits and Claude Code's day over the chat, so they no longer need a page of their own.
- **The AI chat can read everything in Nabız:** turn on the "Nabız" button beside the model in the message box (or Settings
  → AI → Chat) and Claude or Codex looks up what you keep in Nabız whenever a question needs it: your companies and
  products (work, people, legal, tax and bank details, decisions, notebooks, documents and meetings), notes and to-dos,
  the calendar back and ahead, habits, reading, your past chats, the weekly report, snippets and quicklinks, the clipboard history, screenshots, focus, timers and schedules, the weather,
  positions and price alerts and Nabız's settings, besides the Mac itself. Ask "how's my day?" or "what did we decide with
  Acme?"; one search covers all of it. It only reads, never changes anything,
  and what looks like a password or key stays out. While it looks, the chat says where ("Looking at your companies…").
  Other AI apps connected over MCP don't get any of this.
- **Notes and to-dos in Komuta:** Notes is a page with your notes in a column beside the open note (search, a new
  note with ⌘N, ⌥⌘L hides the column), and To-dos gathers every checklist line of every note in one place: tick one
  there and it's ticked in its note, add one and it goes to a "To-dos" note, clear the done ones in one click. The
  panel, the menu, the launcher ("to-dos" is a command of its own) and "Save as note" open them in Komuta; ⌃⌥M still
  floats a note over any app, and any note opens in that floating window from its menu.
- **To-dos with days, times and priority:** type "pay the bill tomorrow 10:00 !" (or "faturayı öde yarın 10:00 !")
  and the day, time and priority are understood — today, tomorrow, weekdays, "5 dec", 5.12, 15:00, ! and !! — and
  shown before you press ↩. The page has Today, Upcoming, All and Done (⌘1–4), groups by late, today, tomorrow, this
  week and later (or by note), ticks with a click or Space and lets the line go a moment later, edits with ↩ or a double
  click, sets a day or priority from the row, deletes with ⌫ and undoes with ⌘Z, and adds to any note you pick. A
  reminder comes on the day (at its time, or 9 in the morning) with Done and "In an hour" on it; late and today's
  to-dos join "Needs you" and the day's brief. Dates are written into the note Obsidian-style (📅 2026-12-01 ⏫), shown
  small and quiet. "todo …" or "yapılacak …" in the launcher adds one.
- **Notes, smoother:** pin notes to the top, the list grouped by day and sortable (last edited, created, title) with
  folding sections, search that marks the words and shows the line they were found in, an Aa menu for headings,
  bold, italic, code, lists and quotes (⇧⌘H, ⌘B, ⌘I, ⌘E, ⌘L, ⇧⌘L, ⌘'), find in the note with ⌘F, duplicate, and
  word and character counts.
- **Notes read like Markdown:** away from the cursor the marks step aside (`**`, `#`, `>`, links' brackets and
  addresses, fences) and come back on the line you're editing, Bear-style. Tables line up in columns with a bold
  header, `---` draws a rule, ``` blocks sit on a tinted panel, quotes get a bar, `[text](link)` links open,
  `~~strikethrough~~`, `==highlight==` and headings down to `######` show as they read, and `![](…)` shows its
  picture under the line — paste or drop a picture into a note and it is kept with Nabız and shown there.
- **Companies:** add your companies with their products under them. A company page holds its work with due dates,
  meetings from your calendar and decisions, documents from its own Finder folder (with expiry dates), details like
  the tax number and IBAN copied with one click, links, people and notes; a product page its code folders, links and
  notes. Work due soon and documents running out join "Needs you". Everything stays on the Mac, encrypted.
- **A brief, a weekly report and search that finds everything:** the overview opens with the day in two or three
  sentences — meetings, what's due, habits, reading and the Mac — written up by Apple's on-device model when it's
  there (never any other). Reports → Weekly report shows a week at a glance: habits day by day, time at the
  screen, meetings, companies' finished work and decisions, and the Mac; an
  optional note on Sunday evening says it's ready. Komuta's search now finds what's inside the pages too: company
  work, people, decisions and details, notes, chats, the next two months of the calendar and Settings, grouped by where they are; ↑↓ and ↩ open one.
- **A real calendar:** day and week on an hour grid (overlapping events side by side, a line at the present moment),
  a month of day squares and a five-week list. Each event opens a card with when, where, notes and Join; beside it a
  small month, the day's free time between 9 and 6 and the hours in meetings. Add an event with ⌘N or a double
  click, pick which calendars show, and add a Google, Outlook or Exchange account through the Mac's Internet Accounts.

## 1.15.1

- The launcher's section titles fold their section shut with a click and open it again with another: a chevron
  shows which way, a folded section shows how many rows it holds, the launcher remembers what you folded, and the
  arrow keys skip folded rows.
- An AI account whose provider says "too many requests" (HTTP 429) keeps showing its last limits, waits as long as
  the provider asks (1 to 30 minutes, longer each time) before asking again, and says it will try again shortly
  instead of "Could not read (HTTP 429)".
- A window screenshot with its shadow keeps the window at its real size, with the same shadow on every side and the
  window in the middle, instead of shrinking it, leaving an empty strip on the right and more space below.

## 1.15.0

- **A launcher that explains itself:** every command says in a few words what it does ("Speed up — closes what sits
  idle", "File shelf — drop files here, drag them where they go later"), and its kind sits on the right (Time, Screen,
  Sound, Window, System) instead of "Command" on every row. Typing ">" alone lists all commands under headings by kind.
  The bottom line shows the signs you can start with — = maths, > commands, / files, : emoji, ? Ask AI — each in a
  key box you can click. The empty field types out examples with what each does ("100 USD → converts currency"), and
  "=" before any calculation lists what you can type. Clipboard images name the app they came from, and shut down
  and restart say it's the Mac. "Actions" (⌘K) is now "More actions", clickable, headed by the row it acts on, with a
  line on what the highlighted one does ("Set an alias — a short name like "sf" finds it first"); a right-click on a
  row opens it too. The empty launcher ends with "How to use it": the signs to start with, ⌘K, and every feature.
- **Habits:** add things you want to do every day (exercise, a walk, 8 glasses of water, your own) and tick them in
  the panel: each row shows the last seven days as small squares and how many days in a row, with Done on hover
  (+1 for a goal above one). Click a row for the whole year in a grid of days like GitHub's, darker the more you
  did; click a square to fill in a day you forgot. The reading plan can be one of them, and Done in either ticks the
  other. A streak of 7, 30 or 100 days gets a word in the menu bar, and a new day starts clean at midnight even
  with the panel open. An optional reminder at your hour names what's still left. "habit" in the launcher; Settings → Habits.
  Everything stays on the Mac.
- **Quote of the day:** one line at the top of the panel, a new one each day, from famous people (Socrates,
  Confucius, Rumi, Yunus Emre, Curie, Einstein…) and any religions you pick — Buddhism, Christianity, Hinduism,
  Islam, Judaism, Sikhism, Taoism — taking turns day by day. Click a saying to see all of it; a verse opens in a
  reading window with its source and "Read in context". Copy is on hover, as on other rows; "quote" in the launcher.
  Only sayings with a known source, all inside Nabız. Settings → Quote of the Day, off by default.
- **Books and a reading plan:** download the Quran (Turkish, English, and the Arabic if you like), the Tevrat (the
  whole Old Testament) or the İncil (the New Testament), in Turkish (YTC) or English (World English Bible), when you
  want them — a verse of the day then opens with the verses around it, and a whole chapter is a click away. Start a
  plan of 30 to 365 days for any of them, or all three side by side: each book is split into equal parts, the panel
  shows one row per book with today's reading, Done moves that book on, and a missed day waits where you left off. An optional reminder comes at your hour on days you haven't read. Files
  come from Nabız's own GitHub releases and are checked before opening; only translations that may be shared freely.
- **A bottom line that takes turns:** the line at the bottom of the panel still starts with how long the Mac has
  been on and its load (and suggests a restart after two weeks), then slides through the battery, the weather, what
  Nabız did today (screenshots, copies, focus blocks), the week and day of the year, up to three world clocks, a tip
  for a feature you haven't turned on yet, and markets, currency or AI limits when their section is off. Pointing at
  it holds it; a click opens what it's about. A meeting about to start and a nearly empty battery stay put. Pick the
  lines and the speed in Settings → Panel; with Reduce Motion it fades instead of sliding.

## 1.14.0

- **Themes:** Settings → Appearance has eight ready-made themes (Nabız, Night, Calm, Terminal, Ocean, Warm, Easy
  reading, Wallpaper) that change the colour, background, text, rows and icon together. Save your own look, share it
  as a `.nabiztheme` file and import someone else's; saved themes go into the iCloud backup with the rest.
- **An icon in your colour:** the app icon takes the accent colour and comes in four looks (Classic, Dark, Glass,
  Mono), in the Dock, the app switcher and Nabız's own windows. Finder keeps the original, so the app's signature stays
  intact.
- **Colour from the wallpaper:** the accent can follow your desktop picture and changes when it does (never orange or
  red, which mean warnings). A colour of your own that's too light or too dark is adjusted in text so it stays
  readable.
- **Themes that change by themselves:** a day and a night theme, switched with macOS's light and dark or at the hours
  you pick, and a theme for while Focus or a Pomodoro block is on. Anything you change by hand stays until the next
  switch.
- **Finer control:** frosted glass can carry some solid colour (Fill), the AI chat and notes have their own text size,
  and the AI chat, notes and launcher their own background. A live preview at the top of the page shows every change.
- **Menu bar order and labels:** put the menu bar's values in any order and give them labels of your own (up to six
  letters), in Settings → Menu Bar.
- **Screenshots, more control:** after dragging an area it stays up to fine-tune — handles, arrows (⇧ for 10 px),
  the size in pixels — and ↩ takes it (or turn on "Capture as soon as I let go"). Lock it to 1:1, 4:3, 16:9, 9:16 or
  a fixed size, take the previous area again (P, or its own shortcut), and give window, whole screen, previous area
  and scrolling capture shortcuts of their own (off by default). Window shots are the real window, with or without
  its shadow, nothing covering it.
- **Scrolling capture:** pick an area and Nabız scrolls the page under it and joins the pieces into one long picture.
- **Recent screenshots:** the last 30 are kept on this Mac (never of password apps) — in Settings → Screenshots and
  by typing "screenshots" in the launcher. Save folder, PNG / JPEG / HEIC with a quality, the app's name in the file
  name, the shutter sound and how long the thumbnail stays are now settings.
- **Hide sensitive info:** one click in the editor covers emails, phone numbers, card numbers, IBANs, IP addresses
  and keys with black boxes; pixelate is now coarse enough that it can't be read back. The editor zooms (⌘+ ⌘− ⌘0,
  pinch) and pans.
- **Screen recording, safer:** pause and resume from the menu bar dot (right-click), or discard and record again. A
  full disk, sleep, an unplugged display, quitting or even a crash keep what was recorded; the next launch puts a
  cut-off recording back in the list. Locking the screen pauses. Password apps and notification banners stay out of
  recordings, nothing typed in a password field is noted, and captions are only made on this Mac. The countdown can
  be 0–10 s and ⎋ cancels it; a longest length, the camera and the microphone can be picked in Settings.
- **Recording export:** H.264, HEVC or ProRes, 30 or 60 fps, 720p, and sizes for YouTube, Shorts / Reels / TikTok
  and Instagram; captions as SRT or VTT; "Clean up the microphone" takes out hum and hiss between words. Record every
  window of one app.
- **AI apps and the screen:** screenshots and recordings over MCP need the Screen switch, never show password apps or
  Nabız's own panel, and a recording counts down on screen first, so you can refuse it with ⎋.
- **VoiceOver and Reduce Motion** across the screenshot and recording editors, the timeline and the recording bar.
- **Old chats tidy themselves:** AI chats you haven't used for 30 days (7, 14, 90 or never in Settings → AI → Chat) go
  to the archive; pinned chats, chats in a folder and unread ones stay. Writing in an archived chat brings it back.
- **Speed up:** one tap in the panel (or "speed up" in the launcher) closes apps you haven't used for 2 hours that
  hold over 300 MB and did no work in the last 10 minutes; apps on your never-close list stay. Suggestions no longer
  offer to quit an app that is exporting, playing sound, on a call or running a build, and check again right before
  quitting. Web pages' helper processes count towards their browser, as in Activity Monitor. It also offers
  simulators nobody looked at for half an hour, a dev server's forgotten second copy and an idle Docker, lists what
  stays open and why (on screen, playing sound, running a coding agent…), and Reopen brings back what it closed.

## 1.13.0

- **Window layouts grow up:** with window shortcuts on (Settings → Windows), the arrows build on each other —
  ⌃⌥← then ⌃⌥↑ puts the window in the top left quarter, on a quarter the arrows step to the one beside it, and the
  same arrow again makes it ½, ⅔ or ⅓ wide. ⌃⌥1–4 go straight to a quarter, ⌃⌥⌫ (or ⌃⌥↩ again on a full-screen
  window) puts it back where it was, and ⌃⌥⌘← → move it to the other display, keeping its half or quarter.
- **Arrange several windows at once:** ⌃⌥G lays out every window on the screen side by side, in quarters or in
  rows, front window first; the launcher also has "Two windows side by side", "Arrange three windows" and "Four
  windows in quarters". A gap between windows can be set, and the launcher adds two thirds, larger and smaller.
- **Hyper key:** Caps Lock can become ⌃⌥⇧⌘ while held (✦), a combination no app uses, so shortcuts you give apps and
  commands in the launcher (⌘K) never clash; tapped alone it's Escape. Settings → Shortcuts, off by default; quitting
  Nabız gives Caps Lock back.
- **Selection bar:** select text with the mouse in any app and a small bar appears over it — copy, search the web,
  open the link, the answer to a sum, translate, ask AI, or change its case in place. Never in password fields.
  Settings → Clipboard, off by default.
- **Double-tap for the keyboard language:** tap right ⌘, right ⌥ or Caps Lock (with the Hyper key) twice on its own
  to go back and forth between your two keyboards, Turkish Q ↔ ABC (Settings → Shortcuts → Keyboard language, off by
  default). Shortcuts with that key work as before.
- **Keyboard language per app** (off by default): switch to an app and the keyboard goes back to the one you last used there (ABC in
  Xcode, Turkish Q in Messages), or to one you pinned for it, with a small label by the cursor saying which. A
  password field's ABC is never learned, and nothing you type is read. "Keyboard: …" and "Switch keyboard" are in the
  launcher. Settings → Shortcuts, off by default.
- **Add to a note:** the selection bar can add the selected text to a "Clippings" note in one click, quoted, with the
  app and the page's address or the window's title and the time; the note you have open stays as it is.
- **File shelf:** shake the pointer while dragging files and a shelf opens under it; drop them, find where they go,
  then drag them all or one by one out of it. The files stay where they are. Settings → Extensions, or "shelf" in the
  launcher.

## 1.12.0

- **Claude Code sessions:** a new panel section lists every running Claude Code session — waiting for your permission
  first (in orange), then working, then idle — with its project and account. "Show" brings its app forward, and a
  notification tells you when one needs permission (Settings → Notifications).
- **Claude Code usage:** the Claude Code section shows how many tokens you used today and in the last 7 days and what
  that would cost at Claude API list prices, with the busiest project; tooltips break it down by model, day and
  project. Each session's tooltip shows what it has used, and Claude's limit windows show what Claude Code used in
  them. Read from Claude Code's own transcripts on this Mac (every account, subagents too); only token counts are
  read and nothing is sent. Turn it off in Settings → AI limits.
- **More for AI apps over MCP:** `claude_usage` gives Claude Code's tokens and API-price worth by day, project, model
  and session; `claude_sessions` lists the running sessions, waiting ones first, with what each has used; and
  `ai_limits` now says where each window is heading — even pace, where the current speed lands by the reset, and
  whether and when it runs out first.
- **Switch account:** each AI account has "Open…", which starts its CLI with that account in a new Terminal, in a
  recent project. When one account is nearly out and another has room, a "Switch account" row says so. Running
  sessions keep their account; nothing needs to close.
- **Hyperliquid positions:** paste a wallet address in Settings → Markets and the panel shows the account value,
  margin and every open position (main dex and HIP-3) with its profit or loss, leverage and liquidation price,
  orange near liquidation and red when close, with an optional notification. Read-only: only the address is sent.
- **A market next to CPU, RAM and GPU:** the panel's header has a fourth meter with BTC's last 24 hours — the move,
  the line and the price. Turn it off or pick another market in Settings → Markets → Chart at the top.
- **Claude Code's cost, everywhere:** the menu bar can show what today's Claude Code use would cost at API prices
  (off by default, Settings → Menu Bar); History shows the cost per day for the last 30 days (hover a day for its
  tokens and models); and Claude Code's own status line can show the 5-hour and weekly limits, today's cost and the
  session's (Settings → AI Limits → Copy setup).
- **Launcher:** the clearest match comes first as a top hit; files, notes and snippets you pick move up next time;
  switch to any open window by typing part of its title (or "windows"); snippets can ask for values
  (`{argument name}`) and put in the selected text (`{selection}`); files, notes and snippets get a preview on the
  right; scripts honour Raycast's `fullOutput`, `compact` and `silent` modes; and the list is built far less often,
  so typing stays light.
- **AI chat can read this Mac** when you allow it (Settings → AI chat, off by default): Claude and Codex may use
  Nabız's read-only tools — system status, limits, calendar, notes, projects, dev servers, markets — and nothing that
  acts. What they read goes to that provider, like the rest of the chat.
- **AI chat:** see what a chat and all of today's chats used, in tokens and API-price dollars; ask about the window you
  were in (launcher "?" or the + menu); link a chat folder to a project so its README comes along; saving no longer
  slows the window while an answer streams.
- **Fixes:** Return runs the highlighted launcher row again, and pastes with formatting in the clipboard list;
  starring a row shows at once; quicklink searches keep `+ & = #`; side chats see the main chat as it is now;
  deleting a chat also deletes Claude Code's own copy of it; an edited message's old pictures are removed.
- **AI limits:** Claude's 5-hour window no longer shows twice (as "5-hour" and "Session"), and an Ultra account
  doesn't show one at all; Grok has xAI's real mark.

## 1.11.0

- **Open source:** Nabız is now free software under the GPL v3. The name and icon stay with the author; forks use their
  own (see TRADEMARK.md).
- **Weather:** the menu bar temperature now has the sky's symbol next to it, and the panel can show a humidity and
  wind row (Settings → Weather).
- **Two accounts of one AI:** a second Claude, ChatGPT or Gemini account gets its own block in the panel with its
  nickname (or e-mail) next to the name. Add one in Settings → AI Limits → Accounts (give it a nickname, sign in in
  the Terminal that opens), or Nabız finds it in `~/.claude-*`, `~/.codex-*` and `~/.gemini-*` folders. An account
  signed in twice is shown once; each can be turned off, and an expired sign-in has a one-tap "Sign in…".

- **AI limits hold steady:** a failed read keeps the last good limits (with their age; the error is in the tooltip),
  the menu bar follows the account with the least left (or the one you pick in Settings), a new "limit has reset"
  notification, "Try again" on a problem row, and "burning fast" waits for enough of the window to tell.
- **Panel:** time to full charge, the network link and local IP (tap for Network settings), disk read/write speed,
  no more GB/s spikes when a network appears; old weather says how old it is and "Pick a city…" shows when there is
  none; markets without data stay as a muted row; Pomodoro offers "Start break" for a lined-up block; new users start
  with their region's currency.
- **Launcher:** Return always runs the highlighted row; Tab or Space after a quicklink keyword asks for the search, and
  there is a default search engine; pastes give your clipboard back and stay out of its history; clipboard history
  keeps formatting (⇧↩ pastes plain), filters by kind and pastes with ⌘1–9; it learns what you pick, keeps 20 recents
  and finds System Settings pages; "not süt al" / "note buy milk" saves a note; scripts take arguments, stop after
  60 s or with Esc; Shortcuts say when they fail.
- **Snippets in any app** (off by default, needs Accessibility): type the prefix (";") and a keyword; `{cursor}` sets
  where the cursor lands. Password fields are skipped.
- **Calculator and dates:** -2^2 is -4, 12/25/2026 reads month first, words like "easter" no longer show a clock,
  money answers say when rates are offline or old.
- **AI chat:** your own instructions (Settings → AI) and per-folder ones; "Write again" keeps earlier answers as
  ‹ 1/3 › versions; follow-ups still see recent images; up to 1,000 chats, pinned and foldered ones never removed;
  answers stop only after a long silence; the window follows the text size and typeface settings.
- **Safer AI:** a CLI is never run without its safety flags — an older one is asked to update instead.
- **MCP:** new `screenshot`, `window_list`, `place_window`, `dev_server_logs` and `clipboard_read`; frames come back as
  pictures; scripts, Shortcuts, sleep and lock need their own switch (off by default); AI apps hear at once when tools
  change, slow tools don't block others, and every tool says whether it only reads.
- **Updates:** installed only when signed by the Nabız team, the old app reopens if anything fails; "Check for updates"
  answers, with release notes and "Skip this version"; Nabız offers to move itself to Applications.
- **Welcome:** a permissions step (Screen Recording, Accessibility, Calendar, Microphone); closing it counts as seen.
- **Recordings:** a list of past recordings with sizes and clean-up of old ones; cancellable export; GIF frame rate and
  width with a size estimate; failures say why. The timed screenshot counts down on screen.
- **Settings and upkeep:** reset lists what it wipes and offers a backup first; failed backups and save errors are
  shown; crash reports fit GitHub's link limit; developer clean-up reports failures and real freed space; desktop
  icons come back if Nabız quit during focus mode.

## 1.10.0

- **Weather** (Settings → Weather): your city's weather in the panel — now with how it feels, rain on the way, the
  next sunrise or sunset and the coming four days — with no location permission (the city comes from your time zone
  until you pick another; only its coordinates go to Open-Meteo). The temperature can sit in the menu bar, `hava` /
  `weather` answers in the launcher, and every row opens the Weather app. Celsius unless your Mac says otherwise.
- Sections added in a new version now appear in their natural place in the panel, even if you reordered it.
- **Safer developer clean-up:** build folders inside projects lose only their Build, Logs and cache folders, never
  the folder itself; nothing is cleaned while Xcode or a build runs; worktrees are only agents' ones, keep any
  ignored file that doesn't rebuild itself (.env, a local database), and are checked again right before removal, as
  are merged branches; node_modules stay for projects with uncommitted changes or a running server; Docker volumes are
  listed and removed by name; unavailable simulators are no longer removed unattended. Anything that changed since the
  scan is left alone, and the message says so.
- **MCP and AI hardening:** a bad `recording_list` request can no longer crash Nabız; exports go only into Desktop,
  Movies, Downloads or Documents and never replace a file; recordings can't be pointed at an image elsewhere on disk;
  turning MCP off and on quickly keeps its socket. Codex runs without its browser, computer-use, plugins and
  sub-agents; every AI is told that pasted or attached text is material, not instructions; Grok's prompt file is
  private and swept after a crash; a stuck CLI is stopped for sure; Gemini's Turkish letters no longer break across
  reads.
- **License:** Nabız is now source-available, not open source. The app stays free to use; the code may be read
  but not copied, reused, built or redistributed without written permission (see LICENSE).

## 1.9.0

- **Made for developers** (Settings → Developer):
  - **Ports:** type `:3000` (or `port 3000`) in the launcher to see who holds it — your server with its project, Docker,
    AirPlay Receiver explained — and stop it or open it; `port` lists every listening port. Typing a port number
    finds the dev server that holds it.
  - **Open a dev server on your phone:** the phone button on a dev server shows a QR code of its network address, and
    says when the server only listens on this Mac (with the flag that opens it: `--host`, `-H 0.0.0.0`…).
  - **Projects** in the panel and the launcher: every git repository in ~/Developer with its branch, changes and
    unpushed commits. Open it in Cursor / VS Code / Xcode or Terminal, start Claude Code (or Codex) there, run its
    package.json scripts (`dev` reuses a server that's already running), open GitHub or its pull requests. Projects
    take shortcuts and aliases like any launcher row. A suggestion when commits sit unpushed for a day.
  - **Docker** in the panel: one row per compose project with its ports; start, stop, restart, logs, a shell, and
    projects started from a folder that no longer exists are marked.
  - **Developer clean-up:** finished agent worktrees, Xcode build folders inside projects, extra iOS runtimes,
    DerivedData, Xcode Previews, never-used simulators, node_modules of idle projects, the pnpm store, npm and
    Homebrew caches, old Playwright browsers, unused Docker volumes, Claude history of deleted projects and merged
    branches — each with its size, cleaned after asking. Worktrees with changes or in use, unmerged branches and
    your code are never touched. The safe ones can run weekly from Schedules; a suggestion past 20 GB.
  - **Simulators:** a menu on each booted simulator for a 9:41 status bar, dark/light mode, opening the copied link,
    a screenshot into the markup editor, recording, and per app a test push, its data folder and resetting its
    permissions. A suggestion when three or more run at once.
  - **Launcher answers:** decode a JWT (never sent to AI or the web), Unix time ↔ date (`now`), `sha256 …` / `md5 …`,
    `uuid` / `ulid` / `nanoid`, `case …` (camelCase, snake_case…), colours as HEX / RGB / HSL / SwiftUI / UIKit /
    Compose, cron explained, `http 429`, `base64 …`, `url …`, `brew` (upgrade, outdated, cleanup in Terminal).
    Copied JWTs, Unix times and names get matching changes in ⌘K.
  - **Notarization:** while `notarytool submit` runs it shows in the panel, and Apple's answer arrives as a
    notification — no polling of Apple in between.
  - **MCP:** `port_info`, `projects` and `docker_containers`, so AI apps pick a free port and reuse what runs.
- **Dev servers in the panel:** every server you started from a project (vite, next, wrangler, `python -m
  http.server`…) shows with its project, ports and how long it has run; hover to open it in the browser, reveal its
  folder or stop it (with the `pnpm dev` wrapper that only ran it). A project running two servers is marked, since
  one is usually forgotten. The launcher can stop them by name, and AI apps get `dev_servers` and `stop_dev_server`
  over MCP, so they can reuse a running server instead of starting a second one.
- **Hide crowded menu bar icons** (Settings → Menu Bar, off until turned on): an arrow and a thin line sit left of
  Nabız; ⌘-drag the icons you don't need left of the line and the arrow folds them away, bringing them back with a
  click and hiding them again after a few seconds.
- **External display brightness:** a Displays section in the panel with a slider for each display (DDC/CI for
  other brands, the system's own for Apple displays), and optionally the keyboard's brightness keys work on the
  external display under the pointer, with an on-screen level (Settings → Shortcuts).
- **Screen recording, Screen Studio style** (⌃⌥R, Settings → Screenshots & Recording): a bar to record the whole
  screen, a window or an area, with the Mac's sound and (macOS 15) the microphone; 3-2-1 countdown, a red dot and the
  time in the menu bar to stop. The pointer is recorded apart from the picture, so the editor draws it smooth and
  larger, rings each click, and zooms in where you clicked, following the pointer with soft springs. Gradient
  background, padding, rounded corners and shadow; drag zooms on the timeline, stretch or add them, trim the start
  and end. Export MP4 (full size, 4K, 1080p) or GIF, or copy a 1080p MP4 straight to the clipboard.
  Also: the camera in a circle or rounded square in any corner (with a live bubble while recording), shortcuts
  pressed shown as a label (never what you type), 16:9 / 9:16 / 1:1 / 4:3 frames, faster parts on the timeline and
  one-click "speed up typing", the pointer fading out when still, and motion blur on fast moves.
  Motion now feels like Screen Studio: a stiffer spring that lands exactly on each click, a press-and-rebound
  click, zooms that arrive as you click and chain into pans, zooms planned in shots. The bar picks the screen, a
  window or an area live like ⌘⇧5. In the editor: cuts, a fixed focus point per zoom, a click sound, solid colour,
  macOS wallpaper or your own picture behind (with blur), the camera in eight spots with any roundness and mirror,
  a waveform and snapping on the timeline, captions transcribed on this Mac (edit a line, or cut those words out),
  and notes with arrows that stay on what they point at.
- **Settings, easier to search:** search now finds single settings, not just pages — in Turkish or English, without
  accents ("karanlik"), by word starts and with a typo forgiven. Results list the pages, then each setting with its
  page; ↑↓ walk them and the page scrolls to the setting and lights it up. Busy pages are split into smaller ones:
  **Shortcuts**, **Backup & Upkeep**, **Screenshots** and **Extensions** have their own pages, and AI is split into
  **Ask AI**, **Chat**, **Dictation** and **AI Limits**. The sidebar gains a **Menu Bar & Panel** group.
- **Easier to find:** the panel's AI section opens the chat (⌃⌥I, its own new shortcut) and quick questions, and an
  **AI chat** tile leads the tools. The menu bar item's right-click menu adds AI chat, Ask AI, Screenshot and Dictate
  with their keys. Settings has its own **AI** group (AI and MCP); AI commands and dictation moved to the AI page.
  In the launcher a question goes to AI first and Web second. Help and the welcome window show AI chat and
  screenshots, and the panel says once what's new in this version.
- **Screenshots with markup** (⌃⌥S, Settings → Screenshots): after a capture a thumbnail slides in at the lower-left —
  copy, save, pin, drag it out as a file, or click to mark it up. The editor has arrows (tapered, line, both ends),
  lines, boxes, ellipses, pen, highlighter, text (outlined or on a label), numbered steps, blur / pixelate,
  spotlight and crop; every mark stays movable and editable, with undo, one-key tools (A, R, T, N…), 1–8 for
  colours and [ ] for size. A frame option adds a gradient background, padding, rounded corners and a shadow.
  Copy text from the image (⇧⌘C), pin it over every app, share it, or mark up the copied image or any file from the
  launcher.
- **MCP server** (Settings → MCP, off until turned on): Claude Code, Claude Desktop, Cursor and other AI apps can use
  Nabız through `Nabiz --mcp`: this Mac's status and busiest apps, AI limits, calendar, maths and conversions, markets,
  rates, notifications, opening apps, window layouts, volume, timers, focus mode, your notes and snippets, and (only
  if you allow it) the clipboard history. One-click "Add to Claude Code / Claude Desktop". It listens on a socket only
  your user can open; restart, shut down and the like are never run.
- **Calendar** (Settings → Calendar): today's meetings in the panel, a heads-up a minute before, one click to join
  Zoom / Meet / Teams / Webex / FaceTime calls; `calendar` and "Join: …" in the launcher.
- **Your own window layouts** (Settings → Windows): any share of the screen, for the front window or a chosen app,
  and sets applied together ("Set: Code"); each is a launcher command you can give a shortcut.
- **Your own AI commands** (Settings → Launcher): a name and a prompt, run on the selected or copied text from the
  launcher or ⌘K. **Translate** with `çevir …` / `translate …` (Turkish ↔ English, by the text's language).
- **Dictation** (Settings → General, ⌃⌥D): speak, press again, and the words are typed where the cursor is;
  on-device when macOS has the language.
- **Backup** (Settings → General): one file with settings, snippets, quicklinks, shortcuts, layouts, AI commands,
  schedules and notes, to load on another Mac; optionally a daily copy in iCloud Drive.
- **AI chat with your own subscriptions:** Claude, Codex, Grok and Gemini through their CLIs on this Mac, or Apple's
  free on-device model (the default). Each provider's own models, defaults and thinking levels (Claude Low…Max, Codex
  per model, Grok Low…Extra); real logos where the provider's app is installed; Apple Intelligence's edge light.
  Sidebar with pinned chats, folders (drag chats in), grouping by date or AI, archive, rename, unread dots and search
  that shows where it matched; one aligned top bar (also in Settings). A chat window like the apps (history, Markdown, code blocks with copy, tables, model and thinking
  pickers, write again with another AI), quick questions in the launcher (`?` or ⌃⌥A) and ready-made tasks for selected
  or copied text. Each AI keeps its own look while it thinks; chats are kept encrypted.
  A question rail in place of the scroll bar (hover for the list, ⌥⌘↑/↓), find in chat (⌘F), images (Claude and
  Codex see them; the others get the text read from them on this Mac), screenshots, PDFs, a draft per chat, edits
  you can cancel, sending while it writes, ⇧⌘C copy the last answer, ⇧⌘⌫ delete the chat. Chats are saved while
  answers come in and on quit; a cut-off answer says so.
  Claude remembers each chat itself, so only your new message goes out (faster, lighter on your limit; it can be
  turned off). A ring by the model shows how full the chat is; a banner warns when the plan's limit is close or used
  up, with another AI one click away, and the model menu shows the plan's limits. Messages sent while it writes wait
  in a queue (send now, edit, remove); "New chat from here" branches from any answer; a notification when an
  answer arrives while you're elsewhere; a live timer while it works, times on messages, a mark on chats that
  failed, ⌘1…9 to switch chats.
  Side chats (⌥⌘S) ask on the side with the main chat as background and can add an answer back; quote what you
  selected (⇧⌘' or the quote button); a grey next-message suggestion from Apple's on-device model (⇥ takes it);
  "Summarize and continue" squeezes a long chat into a summary that goes in place of the old messages.
  Claude, Codex and Grok can search the web when a question needs current facts, with sources (+ → Web search to
  turn it off; nothing else is allowed, no files or commands). ⌘K jumps to the chat search.
- **Show in Dock** (Settings → General, off until turned on): Nabız also sits in the Dock and ⌘⇥ with its own
  menus (About, Settings, Hide, Quit, Edit, Window). Clicking the icon opens the panel; right-clicking lists the
  quick actions. Focus mode and "Hide others" never hide Nabız's own windows.
- **New tools in the panel:** Record and Dictate sit in the main grid; Clean-up (with how much it can free) opens
  the developer clean-up. The AI chat tile mentions Grok and web search.
- **Your own shortcut or alias for any app or command:** in the launcher press ⌘K on a row → "Set a shortcut…"
  (works from any app, e.g. ⌥S for Safari) or "Set an alias…" (type "ss" and that row comes first). Listed and
  removable in Settings → Launcher.
- **Sound:** mute, volume up/down, `ses 40` / `volume 40`, switch the sound output (speakers, AirPods, a display) and
  connect or disconnect paired Bluetooth devices (`bluetooth`, `airpods`) from the launcher.
- **Focus mode blocks websites** (opt-in, Settings → Focus): in Safari, Chrome, Arc, Brave, Edge and Vivaldi, with no
  extension, a blocked site in the front tab turns into a short "You're focusing" page until focus ends.
- **What can it do?** rebuilt: a fixed header (nothing scrolls under the window buttons any more), four tabs (Start,
  Launcher, Tools, Shortcuts) and search across all of it. Feature cards open what they describe, launcher examples
  open the launcher with that text and show their answer on hover, keys are drawn as keycaps.
- **Price alerts:** pick a market and a price; up or down follows from the price itself. Quick targets (±2, 5, 10%),
  how far each alert still is, when it fired, and **repeating** alerts that arm themselves again once the price
  moves 0.5% back.
- Notes: no more empty strip above the header; the header sits in the title bar and drags the window.
- **Apple Notes** option (Settings → General): the notes shortcut, the Notes tool, "New note" and "Save as note"
  open Apple Notes instead.

## 1.8.0

- **Clearer:** every tool confirms what it did in the menu bar ("Desktop icons hidden", "Strong password copied",
  "Focus on · 3 apps hidden"…) and explains itself on hover. The grid starts with the nine everyday tools; the rest
  sit behind **More tools**. A new **What can it do?** window lists the shortcuts, launcher examples you can click to
  try, and every tool (panel footer "?", the menu bar item's menu, Settings).
- **Launcher:** files from Spotlight's index (in searches, or only files with `/`), with Quick Look, copy, copy path
  and Move to Trash in ⌘K; your **Shortcuts** and your own **scripts** as commands (a scripts folder, Raycast-style
  `# @nabiz.title` headers, output copied); **emoji** with `:` in English or Turkish (`:kalp`, `:ates`).
- **Your own shortcuts:** record new keys for the launcher, clipboard, notes and panel in Settings → General.
- **Lighter and safer:** clipboard pictures moved out of memory into their own files; the whole clipboard history is
  encrypted on disk (AES-GCM, key in your Keychain); smaller cached icons; the launcher and notes free their views
  when closed; app search looks up running apps once per keystroke instead of once per app. About 70 MB in use.
- **Crash reports** are kept on this Mac (MetricKit) and can be sent as a GitHub issue from Settings → About.

## 1.7.1

- Tool choices (timer, keep awake, Pomodoro, focus, screenshot, sleep) open right under the tile you tapped.
- **Sleep timer** tool: put the Mac to sleep in 15, 30, 60 or 90 minutes; the tile shows when.

## 1.7.0

- **Calculator, much stronger** (in the launcher; start with `=` for the calculator alone and its history):
  functions (`sqrt`, `√`, `sin`/`cos`/`tan` in degrees, `log`, `ln`, `abs`, `round`…), `pi`, `e`, `5!`, `17 mod 5`,
  `20% of 150`, `2pi`, `3(4+1)`, `ans`; Turkish amounts (`5 bin tl`, `2,5 milyon`); crypto from Hyperliquid
  (`0.5 btc`, `1000 tl eth`); speed, area (dönüm, hectare, acre), volume and energy units; hex/binary/octal
  (`255 hex`, `0xff`); world clock (`tokyo`, `15:00 istanbul to new york`, `9am pst to tsi`); dates
  (`today + 30 days`, `bugün + 3 hafta`, `days until 2027-01-01`, `1.1.2027 ye kaç gün`). Several answers at once
  (other currencies and units), and ⌘K to copy the raw number or the whole sum.
- **Pomodoro:** 25/5 with a long break every fourth block (all adjustable), countdown in the menu bar, sound and
  notification at each change, today's count. From Tools, the launcher or the menu bar item's menu.
- **Focus mode:** hides Slack, Discord, Telegram, WhatsApp, Messages, Teams, Mail (your list) and hides them again if
  they come forward; optionally other apps and desktop icons; can switch macOS Focus through your Shortcuts.
  Pomodoro work blocks can turn it on by themselves.
- **Video download:** paste a YouTube, X, Instagram, TikTok, Vimeo… link into the launcher (or tap the tool with
  it copied) to save the video (best, 1080p or 720p) or only the sound, with progress and a notification.
  Uses yt-dlp; Nabız offers to install it with Homebrew.
- **Screenshots through macOS's own tool:** area, window or whole screen to the clipboard or a file (the system's
  save folder and file type), a 5-second timer, and the recording toolbar (⇧⌘5).
- **Read text or QR on screen** (Vision, Turkish and English), **QR codes** from copied text, **mute the mic**,
  and a **sleep timer** ("sleep in 30 min").

## 1.6.0

- **Notes, rebuilt** (⌃⌥M): as many notes as you like, the first line is the title. Markdown shows as you type:
  headings, **bold**, _italic_, `code`, quotes and clickable links. Lists and checklists continue on Return and end
  on an empty item; click a box (or ⌘L) to tick it, ⇧⌘L for bullets, ⌘B / ⌘I for bold and italic. ⌘P lists and
  searches every note, ⌘N starts one, ⌘[ ⌘] step through them, ⇧⌘C copies the note. Pin it on top or let it
  behave like a normal window; save any note as a .md file. Word count and checklist progress in the footer.
  Empty notes tidy themselves away; the 1.5 note moves over on its own.
- **Actions palette** (⌘K) in the launcher, for the selected row: open, show in Finder, hide, force quit and copy
  path for apps; pin, open, save as a note or snippet, delete and ten text changes (UPPERCASE, Title Case, one
  line, tidy spaces, pretty JSON, Base64 and URL encode/decode) for clipboard items; paste, copy or delete notes;
  copy and edit quicklinks. Searchable, with its own shortcuts.
- **Favourites** (⇧⌘F): starred apps, commands and quicklinks head the launcher and rank higher.
- **Command mode:** start with `>` to see only commands.
- Notes show up in launcher searches; "New note" and "Notes" commands.
- Launcher rows follow the mouse; fewer stray matches ("saf" finds Safari, not "Display off").
- Releases run the test suite before building.

## 1.5.2

- The launcher looks exactly like the menu bar panel again: the same frosted material, or opaque when the panel is
  set to opaque in Settings → Appearance.

## 1.5.1

- AI limit alerts no longer repeat: each alert goes out once per limit window (matched to the hour, since providers
  report the reset time slightly differently each time), never again within 12 hours, and this survives restarts.
- The launcher is always opaque.
- Weekday chips in Schedules no longer wrap; the next run sits on its own line.

## 1.5.0

- **Launcher** (⌃⌥Space) replaces the quick calculator: apps, system commands (lock, sleep, display off, hide
  others, quit all, empty Trash, restart, shut down, log out — the destructive ones ask first), window layouts,
  every tool, timers ("25 dk"), keep awake, maths/currency/units, quicklinks ("g words", "gh", "yt"… editable with
  `{query}`), snippets and recent items. Arrow keys, ↩ and ⌘↩; Turkish letters match their plain forms.
- **Clipboard history** (⌃⌥V): text, links, colours, files and images up to 3 MB, with search, a preview, pinning
  and delete. ↩ pastes into the app you were in (Accessibility permission), ⌘↩ copies. Concealed/transient copies
  from password managers and excluded apps are never recorded. Up to 50–1000 items, forgotten after 1–90 days or
  never; kept on disk only if you choose.
- **Snippets:** saved text pasted by keyword, with `{date}`, `{time}` and `{clipboard}`.
- **Window layouts:** halves, thirds, centre, maximize, almost maximize, next display; opt-in ⌃⌥ arrow shortcuts.
- **Floating note** above every app and Space.
- **Personalization:** 17 accent colours plus the system accent and a custom colour, light/dark/system theme,
  standard/rounded/monospaced type, compact/normal/roomy rows, thin/thick bars, a menu bar icon of your choice,
  and the panel's section order. "Reset appearance" puts it all back.
- ⌘C, ⌘V, ⌘A and ⌘Z work in Settings and the note.
- **Scheduled tasks:** dark/light mode, stop keeping awake, shut down simulators, quit Docker, clean Rust or Xcode
  caches, clear the clipboard, display off, or a reminder, on chosen days at a set time. A missed task (the Mac
  was asleep) catches up within 6 hours. Ready-made presets; "Run now"; next run shown. Settings → Schedules, or
  right-click the menu bar item.
- **Appearance:** accent colour (orange and red stay reserved for warnings), frosted or opaque panel,
  narrow/normal/wide panel, normal or large text, and coloured menu bar values (orange/red when something needs
  attention, green/red for market moves).
- **Timer** tool: 5–60 minute countdown shown in the menu bar, with a sound and a notification at the end.
- Tool tiles keep their titles readable; shorter titles for Speed, Xcode and Rust.

## 1.4.0

- **Rust build caches:** finds Cargo `target/` folders (only ones cargo signed with CACHEDIR.TAG) in ~/Developer,
  ~/Projects, ~/code and ~/src. A **Clean Rust** tool lists each project and its size before deleting, and a
  suggestion appears above 10 GB. Optional automatic clean-up deletes caches not built for 3–30 days; a project
  built in the last 10 minutes is always skipped.
- Signed with Developer ID (Finqt Veri Hizmetleri, team 3Q2LK426HF) and notarized by Apple: the DMG opens without warnings.

## 1.3.0

- **History:** CPU, RAM, GPU and the main AI limit, kept for 7 days at one-minute resolution (about 40 KB on disk).
  Click the meters, or right-click the menu bar item, for the last hour, day or week.
- **Price alerts:** "tell me when BTC goes above 65,000". Set them in Settings → Markets or from a market row's
  **Set alert**. Each alert fires once and waits to be re-armed. Prices are read every 30 seconds while one is set.
- **Docker and Android:** a suggestion when Docker uses gigabytes with no container running, with one-tap Quit.
  Android emulators are listed and shut down next to the iOS simulators.
- **Updates:** Nabız checks GitHub Releases once a day. When a new version is out, **Update** downloads it,
  replaces the app and reopens it.
- **Release builds:** `./release.sh` signs with your Developer ID, notarizes, staples and (with `publish`) creates
  the GitHub release.
- **Tests:** calculator, pace model, formats and version comparison (`swift test`, also in CI).

## 1.2.0

- Heat row (macOS thermal state), battery health (capacity and cycle count) and the charger's wattage while charging.
- Security check: FileVault, firewall, Gatekeeper, SIP and automatic updates. Any that are off become a suggestion
  that opens the right Settings pane.
- Smart alerts (with Notifications on): CPU above 90% for 3 minutes, naming the busiest app; disk under 10 GB;
  battery at 10%.
- Lighter when idle: the panel is not drawn while closed, and the per-app scan runs less often in the background
  (about 70 MB, 0% CPU at rest).
- Shorter section titles.

- Burn rate for AI limits: each window shows where an even pace would be, turns orange or red when it is heading
  for the limit, and says when it runs out at the current speed ("out in 3h 20m"). The faster of the window average
  and the last hour's rate drives the projection, so a sudden burst is caught at once.
- "Use it or lose it" when over half of a weekly limit is left with under a day to go.
- Notifications for a limit that starts burning fast (once per burn) and for unused weekly limits.
- A suggestion when an AI limit is burning fast.
- Settings pages have a header with their icon, title and a one-line description.

## 1.1.0

- ⌃⌥N opens the panel from anywhere, and right-clicking the menu bar item shows a short menu (Panel, Calculator, Settings, Quit).
- Opt-in notifications when memory turns critical or an AI limit has less than 10% left, once per episode.
- A confirmation in the menu bar after quitting an app or shutting down simulators.
- Markets and exchange rates show "Couldn't connect · Try again" when offline instead of loading forever.
- The status pill in the header opens Suggestions.
- "Reset all settings…" in Settings → General; wider Settings sidebar.
- Section headings are plain again (thin dividers, no cards).

## 1.0.0

First release.

- Menu bar values in two-line or one-line style: CPU, RAM, GPU, swap, network, disk, battery, AI limit, market price, exchange rate.
- Panel on the native menu material, with sections that fold, an accordion mode and summaries on closed headings.
- Suggestions with one-tap fixes: shut down simulators, quit the biggest app, manage storage.
- AI limits for Claude, ChatGPT/Codex and Gemini (opt-in), read with the sign-in their CLIs keep on the Mac.
- Hyperliquid markets: crypto on the main dex and stocks, indices and commodities on every HIP-3 dex.
- Exchange rates with daily change, from the European Central Bank.
- Tools:
  - Spotlight-style calculator with currency and unit conversion (⌃⌥Space)
  - keep awake
  - pick a colour
  - screenshot
  - display off
  - dark mode
  - speed test
  - password and UUID generators
  - eject disks
  - clean Xcode
  - hidden files
  - hide desktop icons
  - clear clipboard
- Settings with a sidebar; Turkish and English.
- Universal build (Apple silicon and Intel); DMG packaging with optional Developer ID signing and notarization.
