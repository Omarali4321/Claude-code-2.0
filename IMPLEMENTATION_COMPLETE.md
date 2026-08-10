# AppForClaude - Implementation Complete

## Project Summary

AppForClaude is a native macOS SwiftUI application that provides a GUI wrapper for the Claude Code CLI. Built over three phases, it integrates seamlessly with your existing OmniRoute setup.

## ✅ Completed Features

### Phase 1: Foundation (Previously Complete)
- Native macOS SwiftUI app with MVVM architecture
- NavigationSplitView with resizable sidebar
- Projects, Sessions, and Settings navigation
- Dark/light mode support
- Basic conversation view with message history
- Message input with Cmd+Return shortcut

### Phase 2: Claude Code Integration (Previously Complete)
- Real Claude Code CLI integration via Process/Pipe
- NDJSON streaming with real-time message updates
- Session continuity with `--resume` support
- Environment preservation (ANTHROPIC_BASE_URL, tokens)
- Works through existing OmniRoute proxy (http://127.0.0.1:20128)
- Model: `auto` via free provider

### Phase 3A: Persistence Layer ✅
- JSON file storage in `~/.appforclaude/`
- Projects, sessions, and messages persist across restarts
- Session linking with Claude Code's real session_id
- Project-session relationships preserved
- Message history with thinking and tool use data
- Automatic cleanup on deletion

**Files:**
- `Services/PersistenceService.swift` - JSON file management
- `Services/ProjectService.swift` - Project CRUD with persistence
- `Services/SessionService.swift` - Session CRUD with persistence
- Updated models: `Project.swift`, `Session.swift`, `Message.swift` (all Codable)

### Phase 3B: Enhanced UI Features ✅
- **Directory Picker**: Real project selection via NSOpenPanel
- **Code Blocks**: Syntax highlighting for Swift, Python, JavaScript, TypeScript, Bash, and more
- **Copy Button**: One-click code copying to clipboard
- **Thinking Blocks**: Collapsible internal reasoning display
- **Tool Use Visualization**: Cards showing Bash, Read, Edit, etc. with status badges
- **Terminal Integration**: Real tool output and stderr in terminal panel

**Files:**
- `Helpers/DirectoryPicker.swift` - NSOpenPanel wrapper
- `Helpers/MarkdownParser.swift` - Parse code blocks from markdown
- `Helpers/SyntaxHighlighter.swift` - Regex-based syntax coloring
- `Views/CodeBlockView.swift` - Highlighted code with copy button
- `Views/ThinkingBlockView.swift` - Collapsible reasoning display
- `Views/ToolUseView.swift` - Tool invocation cards
- `Views/MessageContentView.swift` - Composed rich message view

### Phase 3C: App Polish ✅
- **Menu Bar Commands**:
  - File: New Project (Cmd+N), New Session (Cmd+Shift+N)
  - View: Toggle Terminal (Cmd+T), Toggle Sidebar (Cmd+Option+S)
  - Session: Clear Conversation (Cmd+K), Focus Input (Cmd+L), Previous (Cmd+[), Next (Cmd+])
- **Session Management**: Rename and delete buttons in conversation header
- **Project Management**: Rename and delete buttons in project detail
- **Settings Enhancements**: Shows real CLI path and version
- **Open Config Directory**: Button to open ~/.appforclaude in Finder
- **Window State**: Default size (1024×700), theme persistence
- **Confirmation Dialogs**: For destructive actions (clear, delete)

### Phase 3D: Final Polish ✅
- **Typing Indicator**: Animated 3-dot bubble while waiting for Claude's first chunk
- **Error Banner with Retry**: Red banner on failure with Retry and Dismiss buttons
- **Auto-Scroll**: Conversation scrolls to bottom on new messages and typing indicator
- **Full Markdown Rendering**: Bold, italic, inline code, links via AttributedString
- **Export to Markdown**: Save conversation as .md file to Desktop (opens in Finder)
- **Session Navigation**: Cmd+[ / Cmd+] cycles through sessions circularly
- **Sidebar Search**: Filter projects and sessions by name with `.searchable`
- **Settings Defaults**: Default project directory (with file picker), terminal visibility toggle
- **Custom App Icon**: Purple gradient with 2 sparkle stars (Claude-style, 10 sizes)

**Files:**
- `AppCommands.swift` - Menu bar command definitions (incl. session nav)
- `Views/TypingIndicatorView.swift` - Animated typing dots
- `Views/ErrorMessageView.swift` - Error banner with retry
- `Helpers/MarkdownExporter.swift` - Export conversation to .md
- `generate_icon.py` - Python icon generator (Pillow)
- Updated `AppForClaudeApp.swift` - Commands, window config, theme persistence
- Updated `ContentView.swift` - Command handlers, session navigation
- Updated `ConversationView.swift` - Typing indicator, error banner, auto-scroll, export, markdown
- Updated `MessageContentView.swift` - AttributedString markdown rendering
- Updated `ProjectDetailView.swift` - Rename/delete project
- Updated `SettingsView.swift` - Real CLI info, default directory, terminal visibility
- Updated `SidebarView.swift` - Search/filter
- Updated `ContentViewModel.swift` - Error state, retry, streaming state

### Phase 4: Real Interactive Terminal (PTY) ✅
- **POSIX PTY Service**: `openpty()` + `posix_spawn()` for real shell
- **Interactive Shell**: Launches `/bin/zsh` in project directory
- **Async I/O**: `DispatchSource` for non-blocking reads from master fd
- **Keystroke Handling**: Arrow keys, Ctrl+C/D/L, Function keys, Tab, Enter
- **Terminal UI**: Custom NSTextView with monospace font, auto-scroll
- **Terminal Controls**: Restart, Clear, status indicator (Running/Stopped)
- **Process Lifecycle**: Start, terminate (SIGHUP→SIGKILL), restart
- **Signal Support**: SIGINT, SIGTERM, foreground process group signaling
- **Terminal Resize**: TIOCSWINSZ for dynamic column/row adjustment

**Files:**
- `Services/PTYService.swift` - POSIX PTY with posix_spawn
- `Views/TerminalView.swift` - Real terminal UI with keystroke handling
- Updated `ViewModels/ContentViewModel.swift` - PTY management per session
- Updated `Views/ConversationView.swift` - Integrated real terminal
- Updated `AppForClaude.xcodeproj/project.pbxproj` - Added new files

### Phase 5: ANSI Terminal Emulation ✅
- **TerminalScreen**: Pragmatic VT100/xterm screen emulator
- **SGR Styling**: 16-color, 256-color palette, and truecolor RGB support
- **Text Styles**: Bold, dim, italic, underline, strikethrough, inverse, hidden
- **Cursor Movement**: CUP/HVP, CUU/CUD/CUF/CUB, CHA, VPA, CNL/CPL, save/restore (DECSC/DECRC)
- **Erase**: Line (EL) and display (ED) modes, scrollback clear (ED 3)
- **Scrolling**: Scroll region (DECSTBM), scroll up/down (SU/SD), reverse index (RI)
- **Insert/Delete**: Lines (IL/DL) and chars (ICH/DCH)
- **Alternate Screen**: Full-screen apps (vim, less, htop) via 1047/1048/1049
- **UTF-8 Handling**: Incremental decoding buffers split multibyte sequences
- **Rich Rendering**: NSAttributedString with per-run fonts and colors
- **Clipboard**: Cmd+C/V/A handled natively; paste sends to shell
- **Change Detection**: Plain-text comparison avoids cursor jumps on update

**Files:**
- `Helpers/AnsiScreen.swift` - Screen model + escape sequence parser + renderer
- Updated `Services/PTYService.swift` - onOutput delivers raw `Data`
- Updated `Views/TerminalView.swift` - Attributed rendering, paste, cmd shortcuts
- Updated `ViewModels/ContentViewModel.swift` - Per-session TerminalScreen state
- Updated `AppForClaude.xcodeproj/project.pbxproj` - Added AnsiScreen.swift

### Phase 6: Terminal ↔ Claude Bridge ✅
- **Launch Claude from Terminal**: "Claude" button in the terminal toolbar types `claude` into the running shell
- One click starts Claude Code interactively in the project's terminal

**Files:**
- Updated `Views/TerminalView.swift` - "Claude" toolbar button

### Phase 7: Global Status Bar ✅
- **StatusBarView** along the window bottom showing:
  - Active project name (resolved from the selected session)
  - Streaming state: purple "Streaming…" spinner vs. green "Idle" checkmark
  - Terminal status: "Terminal on/off" with live icon
  - Model (`auto`) and OmniRoute endpoint (`127.0.0.1:20128`)
- Ultra-thin material background, top divider

**Files:**
- `Views/StatusBarView.swift` - Status bar UI
- Updated `Views/ContentView.swift` - Wraps NavigationSplitView with status bar

### Phase 8: Stop / Cancel Generation ✅
- **Stop button** in the conversation header while a response is streaming
- `stopClaudeGeneration(for:)` discards the in-progress streaming message and terminates the Claude Code process
- `terminateProcess(for:)` added to `ClaudeCodeService`

**Files:**
- Updated `Views/ConversationView.swift` - Stop button
- Updated `ViewModels/ContentViewModel.swift` - stopClaudeGeneration
- Updated `Services/ClaudeCodeService.swift` - terminateProcess

### Phase 9: Multi-Window Support ✅
- **Open in New Window** context-menu action on any session in the sidebar
- Dedicated `WindowGroup("Session", id: "session", for: UUID.self)` scene opens a standalone session window
- `SessionWindowView` owns its own `ContentViewModel` so state loads independently from disk
- Default window size 900×650, 700×500 minimum

**Files:**
- `Views/SessionWindowView.swift` - Standalone session window
- Updated `AppForClaudeApp.swift` - "session" WindowGroup scene
- Updated `Views/SidebarView.swift` - Open in New Window action

### Phase 10: Context Menus ✅
- **Messages**: Right-click a message → Copy Message Text / Delete Message (with confirmation)
- **Code Blocks**: Right-click → Copy Code
- **Tool Uses**: Right-click → Copy Input / Copy Output
- `SidebarItem` now conforms to `Identifiable` for `.sheet(item:)` / `.confirmationDialog(presenting:)`
- `deleteMessage(_:in:)` added to `ContentViewModel` with persistence

**Files:**
- Updated `Views/ConversationView.swift` - MessageRow context menu + delete
- Updated `Views/CodeBlockView.swift` - Copy Code menu
- Updated `Views/ToolUseView.swift` - Copy Input/Output menu
- Updated `Models/SidebarItem.swift` - Identifiable conformance
- Updated `ViewModels/ContentViewModel.swift` - deleteMessage

### Phase 11: Notifications ✅
- **macOS notifications** when a Claude response completes while the app is in the background
- `UNUserNotificationCenter` with `NSApplicationDelegateAdaptor` delegate
- Banner shown even when the app is frontmost (willPresent)

**Files:**
- Updated `AppForClaudeApp.swift` - AppDelegate, notification setup
- Updated `ViewModels/ContentViewModel.swift` - notify(), response completion hook

### Phase 12: Performance ✅
- **Coalesced terminal refreshes**: PTY output is batched into one `objectWillChange.send()` every ~33 ms (~30 fps) instead of one per read
- **Attributed rendering cache**: `terminalAttributedString(for:)` only re-runs `renderAttributedString()` when the screen's plain text changes
- **Redundant-publish guard**: no publish when visible text is unchanged
- `terminalOutputBySession` no longer `@Published` (driven by the throttled flush)
- Cache invalidation on clear/stop/restart/delete

**Files:**
- Updated `ViewModels/ContentViewModel.swift` - flush scheduler, render cache

### Phase 13: Accessibility ✅
- **Accessibility labels/hints** on: message input, send button, typing indicator, conversation scroll area, terminal output, terminal status, message rows, code blocks, tool use cards
- **Dynamic Type**: all rich text uses scalable system fonts (`.system(.body, design: .monospaced)`, `.caption`, etc.)
- Sidebar already carried `accessibilityIdentifier("sidebar")`; status bar is a labeled container

**Files:**
- Updated `Views/MessageInputView.swift`, `Views/TypingIndicatorView.swift`, `Views/ConversationView.swift`, `Views/TerminalView.swift`, `Views/CodeBlockView.swift`, `Views/ToolUseView.swift`

### Phase 14: Release ✅
- **Release configuration build** verified
- **Version bump**: MARKETING_VERSION `1.0.0`, build 1 (both configs)
- **`build.sh`**: reproducible build + packaging script producing:
  - `build/Release/AppForClaude.app`
  - `dist/AppForClaude-<version>.zip` (signed-app zip via `ditto`)
  - `dist/AppForClaude-<version>.dmg` (drag-and-drop DMG via `hdiutil`)
- Settings "About" section reads the real version/build from the bundle

**Files:**
- `build.sh` - Build & packaging script
- Updated `AppForClaude.xcodeproj/project.pbxproj` - MARKETING_VERSION 1.0.0
- Updated `Views/SettingsView.swift` - Bundle-driven version/build

### Phase 15: Final Polish ✅
- `.gitignore` for build/, dist/, logs, Xcode user state
- This document updated to cover Phases 6–15
- Pre-existing `ColorScheme?` switch warning silenced

## Architecture

```
AppForClaude/
├── AppForClaudeApp.swift          # App entry, commands, window config
├── AppCommands.swift              # Menu bar definitions
├── Views/
│   ├── ContentView.swift          # Main navigation split view
│   ├── SidebarView.swift          # Projects/Sessions/Settings sidebar
│   ├── DetailView.swift           # Routes to project/session/settings
│   ├── ConversationView.swift     # Message list with rename/delete
│   ├── MessageInputView.swift     # TextField with send button
│   ├── ProjectDetailView.swift    # Project info with sessions list
│   ├── SettingsView.swift         # Theme, CLI info, config directory
│   ├── TerminalPanelView.swift    # Tool output display
│   ├── CodeBlockView.swift        # Syntax-highlighted code
│   ├── ThinkingBlockView.swift    # Collapsible reasoning
│   ├── ToolUseView.swift          # Tool invocation cards
│   ├── MessageContentView.swift   # Composed rich messages
│   ├── TypingIndicatorView.swift  # Animated typing dots
│   ├── ErrorMessageView.swift     # Error banner with retry
│   ├── TerminalView.swift         # Real interactive terminal
│   ├── StatusBarView.swift        # Global status bar (project, streaming, terminal, model)
│   └── SessionWindowView.swift    # Standalone multi-window session
├── ViewModels/
│   └── ContentViewModel.swift     # App state + persistence coordination
├── Models/
│   ├── Project.swift              # Codable project model
│   ├── Session.swift              # Codable session (with claudeSessionId)
│   ├── Message.swift              # Codable message (thinking, toolUses)
│   └── SidebarItem.swift          # Navigation enum
├── Services/
│   ├── ClaudeCodeService.swift    # CLI integration, session management
│   ├── PersistenceService.swift   # JSON file storage
│   ├── ProjectService.swift       # Project CRUD
│   ├── SessionService.swift       # Session CRUD
│   └── PTYService.swift           # POSIX PTY terminal service
└── Helpers/
    ├── DirectoryPicker.swift      # NSOpenPanel wrapper
    ├── MarkdownParser.swift       # Code block extraction
    ├── SyntaxHighlighter.swift    # Token-based highlighting
    ├── MarkdownExporter.swift      # Export conversation to .md
    └── AnsiScreen.swift           # ANSI/VT100 terminal screen emulator

Data Files:
~/.appforclaude/
├── projects.json                  # Array of Project
├── sessions.json                  # Array of Session
└── messages/
    └── <session-uuid>.json        # Array of Message per session
```

## How It Works

1. **App Launch**: Loads projects and sessions from `~/.appforclaude/`
2. **Project Selection**: Directory picker lets user choose real project folders
3. **Start Session**: Creates session, starts Claude Code CLI in background
4. **Send Message**: 
   - Writes user message, starts streaming assistant message
   - Calls `claude -p --resume <session_id>` with message on stdin
   - Parses NDJSON events (text, thinking, tool_use, tool_result)
   - Updates UI in real-time as chunks arrive
   - Saves claudeSessionId for future --resume
5. **Message Display**: Renders with code blocks, thinking, and tool use cards
6. **Persistence**: Auto-saves after each message, survives restarts
7. **Session Resumption**: On relaunch, --resume with persisted claudeSessionId

## Critical Constraints (Preserved)

✅ Does NOT build our own AI API  
✅ Does NOT add Anthropic/Gemini/OpenAI API integrations  
✅ Does NOT modify ~/.claude or OmniRoute configuration  
✅ Does NOT add another AI provider  
✅ Does NOT hardcode API keys or store credentials  
✅ Preserves ANTHROPIC_BASE_URL (http://127.0.0.1:20128)  
✅ Uses model `auto` through OmniRoute  
✅ Keeps existing MVVM architecture  
✅ Reused existing code where possible  

## Build & Run

```bash
cd /Users/macbookomar/Projects/AppForClaude
xcodebuild -project AppForClaude.xcodeproj -scheme AppForClaude -configuration Debug build
open /Users/macbookomar/Library/Developer/Xcode/DerivedData/AppForClaude-*/Build/Products/Debug/AppForClaude.app
```

Or open `AppForClaude.xcodeproj` in Xcode and press Cmd+R.

### Release Build & Package

```bash
./build.sh              # builds Release, creates dist/AppForClaude-1.0.0.zip + .dmg
./build.sh --skip-dmg   # zip only
./build.sh --clean      # wipe build/ and dist/ first
```

Artifacts land in `dist/AppForClaude-<version>.{zip,dmg}`.

## Testing Checklist

- [x] Build succeeds without errors
- [x] Persistence round-trip verified (projects, sessions, messages)
- [x] App icon generated and included in build
- [ ] Launch app, click "New Project", select directory
- [ ] Project appears in sidebar with correct name
- [ ] Click "Start Session" for project
- [ ] Send message "hello", verify streaming response
- [ ] Quit app (Cmd+Q), relaunch
- [ ] Project and session still present
- [ ] Open session, verify message history preserved
- [ ] Send another message, verify --resume works
- [ ] Test code blocks: "Write a Python fibonacci function"
- [ ] Test thinking: visible in collapsed block
- [ ] Test tools: "What files are in the current directory?"
- [ ] Test terminal: tool output appears in terminal panel
- [ ] Test rename session (pencil icon)
- [ ] Test delete session (trash icon)
- [ ] Test rename project
- [ ] Test delete project (deletes sessions too)
- [ ] Test menu commands: Cmd+N, Cmd+Shift+N, Cmd+T, Cmd+K, Cmd+L
- [ ] Test Settings: CLI path and version shown
- [ ] Test "Open Config Directory" button

## Known Limitations

- Syntax highlighting uses regex (simple but effective for common languages)
- Session list doesn't show message count or last updated
- `generate_icon.py` requires Python 3 + Pillow (`pip3 install Pillow`)
- Terminal emulator covers common VT100/xterm sequences; exotic protocols (bracketed paste, mouse reporting, sixel) are not yet supported
- Screen width is capped at 240 columns (pathological single-line output wraps)
- The text view doesn't render a true block cursor; the OS caret tracks roughly
- Split view in the detail area is not implemented; multi-window serves the same use-case

## Next Steps (Future Enhancements)

- Bracketed paste + mouse reporting (needed for advanced TUI apps)
- Split view for viewing two sessions side-by-side
- Search within a conversation
- Message editing / re-sending
- Localization (i18n)
- Unit tests for AnsiScreen, SyntaxHighlighter, PersistenceService

## Dependencies

- **macOS 14.0+** (for SwiftUI features)
- **Xcode 15.4+**
- **Claude Code CLI** (must be in PATH or ~/.local/bin/claude)
- **OmniRoute** running on http://127.0.0.1:20128

## Files Modified/Created

**New Files (Phase 3):**
- Services/PersistenceService.swift
- Helpers/DirectoryPicker.swift
- Helpers/MarkdownParser.swift
- Helpers/SyntaxHighlighter.swift
- Views/CodeBlockView.swift
- Views/ThinkingBlockView.swift
- Views/ToolUseView.swift
- Views/MessageContentView.swift
- AppCommands.swift

**New Files (Phase 4-5):**
- Services/PTYService.swift (real POSIX PTY shell)
- Views/TerminalView.swift (interactive terminal UI)
- Helpers/AnsiScreen.swift (VT100/xterm screen emulator)

**New Files (Phase 6-15):**
- Views/StatusBarView.swift (global status bar)
- Views/SessionWindowView.swift (standalone multi-window session)
- build.sh (release build + zip/dmg packaging)

**Updated Files (Phase 6-15):**
- Views/ConversationView.swift (stop button, message context menu + delete)
- Views/TerminalView.swift (Claude launch button, accessibility)
- Views/CodeBlockView.swift, Views/ToolUseView.swift (context menus)
- Models/SidebarItem.swift (Identifiable)
- ViewModels/ContentViewModel.swift (stop/cancel, notify, message delete, ~30fps terminal coalescing, render cache)
- Services/ClaudeCodeService.swift (terminateProcess)
- AppForClaudeApp.swift (AppDelegate, notifications, "session" scene, colorScheme warning fix)
- AppForClaude.xcodeproj/project.pbxproj (MARKETING_VERSION 1.0.0, new files)
- SettingsView.swift (bundle-driven version/build)

**Modified Files:**
- All models (added Codable)
- Services/ClaudeCodeService.swift (extract thinking/tools, return session_id)
- Services/ProjectService.swift (real persistence)
- Services/SessionService.swift (real persistence)
- ViewModels/ContentViewModel.swift (persistence, terminal output, session linking)
- Views/ContentView.swift (command handlers, message loading)
- Views/ConversationView.swift (rich messages, rename/delete, focus input)
- Views/ProjectDetailView.swift (rename/delete)
- Views/TerminalPanelView.swift (real output binding)
- Views/SettingsView.swift (real CLI info)
- AppForClaudeApp.swift (commands, window config, theme persistence)
- AppForClaude.xcodeproj/project.pbxproj (added all new files)

---

**Status: Ready for testing and daily use** 🎉
