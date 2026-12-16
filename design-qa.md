# TruGit native redesign QA

The reference was the updated TruGit canvas in Safari. The editable preview supplied the rendered reference, and the local TSX export supplied the earlier markup and layout details.

The native comparison used the isolated TruGit E2E build and disposable repositories. Safari and the 1340 × 800 point app window produced 2× captures, at 3716 × 2410 and 2680 × 1600 pixels respectively. The Safari capture includes browser chrome and a larger viewport. Visual judgments use corresponding toolbar, dropdown, graph, and resolver regions at their native density. Repository names, active Git operations, file counts, and commit authors differ between the reference and the fixtures.

## Findings and fixes

| Priority | Finding | Fix and verification |
| --- | --- | --- |
| P1 | The repository switcher used a narrow native popover and the Actions menu used standard menu presentation. Opening the switcher could leave keyboard focus in the source list. | The switcher now uses the canvas’s 460-point two-column layout with a pinned-group rail and live repository search. The Actions card is 248 points with left-hand flyouts and grouped rows. A rerun opened the switcher from a focused reference filter, typed into the switcher, and opened the matching repository. A Branch Actions flyout opened the real branch-creation dialog. |
| P1 | The earlier native build lacked the dedicated multi-file conflict workspace. | The resolver now opens from the toolbar, workspace, or Command Palette. It shows actual conflicted paths and progress with Hunks, Split, and Merged views. Two files were resolved and staged through the native UI, Continue unlocked after both files were staged, and Git confirmed a two-parent merge commit and a clean worktree. |
| P2 | The initial build placed an empty titlebar row above the full toolbar. | The integration brings the toolbar into the native titlebar, reserves the system window controls’ area, and leaves the native traffic lights and window dragging available. The later app capture shows one window toolbar row. |
| P2 | Commit subjects and Actions labels looked heavier than the canvas. Narrow saved columns clipped even short branch names and dates. | Safari Web Inspector showed 12.5 px, weight 400, normal tracking, and 18.75 px line height for the Actions label. The native panel now uses regular 12.5-point system text and a 29-point row with a 2-point gap. History uses regular 12.5-point subjects, 11.5-point authors, 11-point monospaced numeric dates, and 10.5-point tracked headers. The refined graph capture showed `main` and complete numeric dates in the previously cramped layout. |
| P2 | The command palette initially accepted only predefined commands. | The Spotlight-style panel now searches real commits, branches, tags, and commands. The native check found a real commit by message and opened its inspector. |

## Fidelity review

- **Typography and spacing.** Compared the Actions text hierarchy and row spacing using the rendered captures and Safari’s computed values. Compact metadata, file paths, code, and dates use monospaced type. The native graph keeps adjustable columns and saved user widths.
- **Color and surfaces.** Compared graphite window and panel fills, low-contrast borders, selected rows, focus highlights, and green addition and amber conflict indicators. Native button and system control rendering can vary by macOS version and accessibility settings.
- **Icons and image quality.** The compared panels use live SF Symbols and native graph drawing. Personal avatars and repository data come from TruGit’s existing data. The fixture uses initials and the reference uses different authors. At 2× the graph and text remain sharp.
- **Copy and state.** The Actions menu reflects real permissions, remotes, and the current Git operation. The resolver reports actual unresolved files and keeps Save and Stage separate from Continue. Checked native filtering, branch flyouts, split and unified diff selection, staging one selected file, merge-commit Quick Look, and the resolver’s transition from two unresolved files to a completed merge.
- **Coverage.** The desktop captures compared dark appearance. Exact full-window pixel parity, a live GitHub review, and all zoom and accessibility combinations were outside the rendered checks.

## Earlier graph-label design review

# TruGit workspace review

Compared the supplied wide GitKraken workspace and branch-label crop with native TruGit windows showing a selected merge in a local test repository.

| Area | Observed result |
| --- | --- |
| Branch labels | The first build displayed a horizontal scrollbar under two labels. The revised build fits labels on one line and opens a native menu when space runs out. With four refs at one commit, the row displayed the current branch and +3. Selecting Show Label in Graph moved another branch into the visible position. |
| Toolbar | The first render hid the current repository and branch names. The revised selectors display both values beneath their captions. |
| Layout | At laptop and ultrawide widths, the graph columns line up with the commit records. The right inspector scales with the window and supports manual resizing. |
| Commit inspection | Path and Tree views show changed files. View all files exposes unchanged paths. Selecting an unchanged Swift file displayed its historical contents inline. |
| Git controls | Temporary repositories with a local bare remote exercised branch switching, stash, pop, push and fast-forward pull. Undo and Redo apply to a branch switch. |

The test repository has fewer commits and references than the screenshot. Hosted account, team, and issue panels are outside this local Git workspace.

## Graph label hover

Compared the supplied branch hover crop with a native TruGit window using the same current branch name and a remote release branch. The expanded badge starts at the compact label’s top-left corner. Two references occupy two 24-point rows. The checkmark, full branch name, and repository-type icon fit on one line. TruGit retains the remote prefix so the destination is visible.

Tested hover on a label, the overflow count, and the corresponding graph node. Moving away collapsed the stack without changing graph selection. Hit testing resolved the expanded local and remote rows separately. A second fixture with 19 references showed a scrollable stack.

Prior graph-label review passed.

An AppKit integration check opened the stack on the first hover event. It dragged the second local branch out of one stack and delivered the drop to the second branch in another. The check drove the native drag callbacks in-process and verified that Branch Actions offered merge into the destination and rebase onto the destination.

## Final native verification

Xcode compiled the final SwiftUI and AppKit sources and ran five focused macOS UI tests with zero failures.

- Selected incoming conflict lines, staged the exact incoming bytes, and created a two-parent merge commit.
- Clicked the painted Both choice at 125% and verified the combined bytes in the Git index.
- Opened the anchored review popover and checked that approval went to the reviewed commit in the isolated GitHub fixture.
- Exercised the zoom controls from 75% to 175% and reset with the keyboard.
- Opened Changes by keyboard through the Command Palette at 125%, selected a painted file row, and verified that only that file staged and unstaged.

The standard native titlebar controls, resizable columns, and confirmation dialogs follow system behavior. The review comparison uses the real content and available commands of each repository. Visual coverage is limited to the rendered desktop states described above.

## Breadcrumb and modal refinement

The supplied 994 × 114 pixel crop and live Safari canvas show a group chip, repository name, slash, monospaced branch, and trailing chevron in a single button. The native comparison uses a disposable `app` repository on `mobile-production-qa` in the `Kingdom Flow` group. The leading icon was removed at the user's request. Branch switching and tab organization are available in the chooser. The management strip supports close, grouping, renaming, collapsing, and drag ordering.

| Priority | Finding | Fix |
| --- | --- | --- |
| P2 | The first native breadcrumb had a large gap between `app` and the slash due to flexible label frames. | Size each label to its text, cap long labels, and keep the entire painted control clickable. |
| P2 | Native Quick Look used a 470-point sheet, an edge-to-edge diff, and an icon-only copy button. The Safari canvas used a 768-point surface with an inset diff and a visible Copy Path label. | Set the sheet to 768 points wide, add the inset and border, and show the copy label. |

The shared modal surface uses a 14-point radius, graphite fill, subtle border, 15-point semibold headings, and 12.5-point body text. Branch naming, alias editing, and group naming share their field spacing and footer. Destructive confirmations have a labeled action and a separate Cancel control. Quick Look uses monospaced paths and diff text, semantic change colors, and native symbol icons. The real Git diff supplies the rows and hunk counts, so line content and modal height differ from the canvas sample. macOS supplies sheet placement and the system file chooser. The hosted review is anchored to its toolbar action.

Native UI tests clicked the branch portion of the breadcrumb to open the chooser, edited an alias, and renamed, collapsed, and ungrouped a repository group. They also exercised clone and initialize, tag deletion cancellation, unstaged-change discard, pull request closure, merge abort, and force-push lease protection against a stale remote tip. The remotes and hosted requests were local fixtures.

The initial branch test found that clicking the Actions disclosure could activate New Branch directly after the submenu appeared. The flyout now sits beside the menu in its own view, keeping the disclosure's frame stable. The rerun opened the submenu, verified duplicate-name protection, then created and checked out a valid new branch.

Compared the revised 3736 × 2410 pixel native window and 1536 × 980 pixel Quick Look sheet against the 3716 × 2410 Safari capture at 2×. The breadcrumb showed the matching group, repository, and branch in a compact line with a neutral group chip, muted monospaced branch, and no leading icon. The chooser focused its search field on click and on ⌥⌘P. The revised Quick Look matched the 768-point reference width, the inset dark diff, and the labeled copy control. Native Quick Look also exposes the selected diff layout, wrapping, and Git comparison metadata. Visual verification covered the dark desktop breadcrumb, chooser, a naming form, and Quick Look.

## Commit history refinement, December 14, 2026

The first image attached to the request is the visual target. The second shows the existing native app at 125% zoom. Both show dark history windows with a selected commit. The reference is about 1800 × 1036 points at 2× (roughly 3600 × 2072 pixels). The local comparison uses a 1340 × 800 point window captured at 2680 × 1600 pixels in the isolated macOS test app. Native points are the layout unit. The smaller window and disposable repository change the author, number of branches, selected commit, and available message length.

### Findings and verification

| Priority | Finding and effect | Change and evidence |
| --- | --- | --- |
| P1 | The original capture cuts off dates and gives the graph much more space than its visible lanes need. | Automatic message width now accounts for the resolved widths of all other columns. At 125% the test measured the date edge against the inspector with a two-point tolerance. The full date is visible. Dense lanes scroll independently. |
| P2 | Wide saved panes and narrow reference columns persisted in the first pinned-branch capture. The branch heading was truncated. | Reset History Layout on the header restores the 228-point sidebar and automatic inspector and table widths. The native test dragged a divider and verified the reset. Narrow columns use shorter headings. The default capture shows all five full headings. |
| P2 | The expanded reference and parent cards pushed the file list well down the inspector. | The default capture shows a two-line subject, author, parent SHA, real line totals, and the Path and Tree controls above the first file. Branch actions remain available at branch tips. The alternate-theme test opened the references and actions menus and the file diff. |
| P2 | The first uppercase heading changed its accessibility label. An initial test also forced Path through a launch argument while attempting to select Tree. | Restored the mixed-case accessibility label. Verified the heading, then exercised the actual nested file and folder controls without forcing the preference. |

### Visual checks

- Compared full-window captures at one pixel per native point in `.build/history-default.png` and `.build/history-125.png`. The latter uses explicit saved widths. The earlier pinned state is in `.build/pins.png`. The original 2× captures are local Xcode test attachments in `.build/history-final/` and `.build/initial-check/`.
- Checked `.build/history-detail.png` and `.build/inspector-detail.png` at 2×. The 40-point rows and 29-point header align with the target at 100%. The message and author use regular system type, metadata uses monospaced text, and the file names and directory lines remain distinct. The native font metrics and weight differ slightly from the web screenshot.
- The dark canvas, subtle separators, blue checked-out label, muted graph edges, colored status letters and file-type symbols remain sharp. Native selection highlighting, Changes navigation, custom avatars, Quick Look, sorting, View all files and the status bar remain available. The app uses real repository state for pins and conflicts.
- The 125% Path capture in `.build/history-125-path.png` shows +3 and −1. The nested file disappears in the collapsed Tree and returns in Path. One repeat lost the app window before the commit could be selected. The isolated rerun of the same build passed.
- Scope covers the standard Debug build and 11 distinct focused macOS UI tests that passed across iterations with disposable repositories. No exact full-size comparison against the personal repository or full regression suite was performed.

### Action feedback and graph labels, December 14, 2026

- Held a push to a disposable local remote while the command palette closed. The toolbar highlighted Push and kept it disabled until completion. Pull stayed idle. Verified that Commit and Push kept its progress label while the same remote was waiting.
- Compared four consecutive toolbar crops from the isolated app. The glyph highlight moved in the standard run. The four crops were byte-identical when a temporary test override selected the Reduce Motion path. Removed the override after capture. The macOS accessibility setting was unchanged.
- Measured the gap between the paired tag and remote controls at 100% zoom and a truncated checked-out branch and its remote at 125%. Both matched the six-point gap scaled by zoom within one point. Verified that the overflow preview still only showed hidden labels and that the paired remote remained independently clickable.

### PR actions and links, December 14, 2026

- The PR header shares the workspace Actions trigger, dropdown host, hover rows and separators. The approval fixture checked for all six actions before submitting a review. Request changes still requires a summary. Cancelling Merge and Close leaves the PR open.
- The command palette accepted a link in Go to PR, rejected a lookalike host, and opened a closed PR in a different repository from a URL with a file fragment. The cross-repository test used the native text field and Return.
- The isolated GitHub transport verified the chosen squash method and reviewed head SHA, the success notice and the Merged row in Closed. A changed head prevented the write. A denied write kept the PR open and showed the Contents permission guidance.
- The tests use local Git repositories and fixture HTTP responses. They do not exercise real GitHub authorization, branch protections or a live merge.

### Pull request conversation, December 16, 2026

The reference was the **TruGit 0.2.39 macOS Prototype** canvas in Gemini, PR #34, Conversation, collapsed description and three comments. The matching export was `~/Downloads/trugit_0_2_39_macos_prototype (1).tsx`, especially lines 3966–4828. The earlier TSX in the repository predates this timeline.

The 3840 × 2410 reference was captured at 2×. Its PR detail area begins near (1034, 282) and measures 2806 × 2128 pixels. The SwiftUI fixture render in `.build/conversation/1403-1064.png` uses the same 1403 × 1064 points at 2×. Comparison excluded Gemini controls and the two navigation columns. The local render opens the conversation directly and supplies the reference file count. It uses a disposable PR #42 with the same description, comments and check text. The number and available reviewer records differ. The user’s GitHub data determines those fields in the app.

| Area | Finding and verification |
| --- | --- |
| Layout | Compared the full detail pane and the 1540 × 810 Retina crop in `.build/conversation/comments.png`. The centered feed spans 768 points. The 24-point rail places the avatars just outside the 744-point cards. The header and body insets, 16-point gaps, right-aligned dates and Reply positions follow the export. The checks pane occupies 296 points. |
| Typography | The first native render looked heavier than the antialiased canvas at these sizes (P2). A local weight comparison informed the adjusted SF weights and tracking. The final three comment bodies match the sample line breaks. Headers use 11.5 points, role labels 10, timestamps 11 and prose 12.5. SF Mono is used for line references and code. Native glyph edges and fractional line metrics can still differ. |
| Colors and assets | The default conversation uses the reference Graphite canvas, panel, card, hairline and muted text values. The first strip colored extra identifiers (P2). The final one highlights the import keyword and string, leaving the other tokens plain. Lucide vectors, TruGit’s assigned avatars and the tinted path chip were checked at 2×. |
| Content and controls | The example author, AI reviewer and CI bot show separate role chips. Backticks stay visible in the sample text. The taller capture in `.build/conversation/1403-1360.png` includes the composer. The PR action permissions and confirmation dialogs remain in force. Checklist toggles last for the current view. |
| Smaller panes | The reviewed count crowded the tabs at high zoom (P2). The compact count keeps the tabs on one line in the 590 × 800 capture at 150%. The 700 × 900 light capture also shows the fallback layout. Below 760 scaled points the inspector follows the composer. |

The local tests use a fixture transport and made no live GitHub requests. The first 500-row description run exposed an unreliable heading lookup. The collapsed preview now lays out at most five table rows and constrains hit testing to the visible preview. The test checks the heading text and its position in the scroll view’s accessibility snapshot.

The tab-switching test also caught a 20-point shift in the last comment. Keeping both headers mounted exposed duplicate accessibility buttons. Each pane now reserves its own header height while hidden, with only the selected header mounted. The test keeps its original four-point tolerance. The last native 1403 × 1064 capture matched the earlier reviewed native capture byte for byte.

The macOS Debug and E2E builds passed. Thirteen distinct UI tests passed across the local runs. The last run passed all four selected tests covering the description and checks, quote preview and file navigation, tab scroll position and the 500-row description. Other runs covered thread paging, long replies, reviewer requests, comment routing, Markdown, code context, load failure recovery, review submission, and merge and close confirmations.

### Conversation performance, PR controls and notifications, December 16, 2026

Both photos show the same report from v3.2.1 build 50. The main thread was unresponsive for at least six seconds with SwiftUI measuring text and laying out views. The local runs on macOS 27.0.1 did not reproduce the original incident. The new hang report records a short activity label for loading the conversation, laying out the description or rendering comments. It does not include PR content.

Compared the working tree with v3.3.0 (`014d726`) using a local SwiftUI host at 1403 × 1064 points. Both builds opened Conversation directly with a 500-row Markdown table, 100 long comments and one inline code thread. Each measurement covered two seconds after creating a fresh view. Each fixture ran in the order working tree, v3.3.0, v3.3.0, working tree. Excluding one warm-up per run left ten samples per build. These are median main-thread CPU times during the measurement window. They exclude live network latency.

| Fixture | v3.3.0 | Working tree | Reduction |
| --- | ---: | ---: | ---: |
| Repeated comment text | 231.5 ms | 146.5 ms | 37% |
| Distinct comment text | 241.5 ms | 150.0 ms | 38% |

The three reference cards in `.build/conversation/perf-comments.png` match the previously reviewed native crop byte for byte. The updated PR action styles keep the distinct Submit review, Comment, Close pull request and merge controls. The native Files changed capture shows the new review navigation and Viewed checkbox.

The bell immediately before Settings uses the workspace toolbar and dropdown styles. The fixture in `.build/conversation/bell.png` shows a single unread item for a PR with both an assignment and a review request. UI checks covered opening the correct repository, marking all as read, relaunching, switching accounts and using the bell with macOS banners denied. GitHub traffic and banner delivery were simulated.

At 125% zoom, the reviewed filename had a strikethrough that prevented text recognition after relaunch. The file buttons now follow the prototype export at lines 4858–4876. A check appears beside the line counts and the filename stays legible. The unchanged navigation tests passed at 100%, 125% and 150%.

The Debug and E2E builds, standalone theme, pull monitor and crash report checks, and 19 distinct UI tests passed across the local runs. The 401-thread conversation with 180 replies and the 500-row description produced no hang reports. Switching panes preserved the selected file and scroll position without refetching either pane.

### In-app menus, December 16, 2026

The shared menu uses the workspace Actions dropdown as its reference. Rows use 12.5-point text, 13-point symbols, a 29-point highlight with a two-point gap, and the active theme’s selection, foreground and deletion colors. Menus scale with app zoom. Long lists scroll, and submenus can open to the left at the screen edge.

The source audit covered the 22 SwiftUI context menu sites, AppKit commit and stash menus, action menus and popup selectors. The remaining SwiftUI pickers are eight segmented controls and one radio group. The macOS menu bar, system panels and secure text editing remain system-owned. Standard editor commands come from the active text view so enabled actions reflect its selection.

Local fixture checks covered the History header, stash deletion and cancellation, PR context actions, a tag destination inside a sheet, repository aliases and nested tab groups, branch deletion with confirmation, and both Feedback options. The Feedback test used a fixture transport. No issue was submitted to GitHub.

The light-theme capture initially showed square material behind the rounded panel. Masking the material separately removed those corners. Final captures in `.build/menus/` show the Sonoma Daylight branch submenu at 125% (`light.png`), Sequoia Obsidian deletion choices (`dark.png`) and the branch filter’s text menu (`editor.png`). Control-click, keyboard navigation, typing to select, Escape, and outside clicks passed. The Debug and E2E builds passed. Nine distinct tests passed across the runs, including all six in the final run.

final result: passed
