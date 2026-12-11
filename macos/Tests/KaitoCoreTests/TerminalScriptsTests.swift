import XCTest
@testable import KaitoCore

final class TerminalScriptsTests: XCTestCase {
    func testQuoteAndTty() {
        XCTAssertEqual(TerminalScripts.quote("a \"b\" \\c"), "\"a \\\"b\\\" \\\\c\"")
        XCTAssertEqual(TerminalScripts.ttyPath("ttys003\n"), "/dev/ttys003")
        XCTAssertNil(TerminalScripts.ttyPath("??"))
        XCTAssertNil(TerminalScripts.ttyPath(""))
        XCTAssertEqual(TerminalScripts.ttyPath("/dev/ttys001"), "/dev/ttys001")
    }

    func testScripts() {
        let f = TerminalScripts.focusTerminal(tty: "/dev/ttys003")
        XCTAssertTrue(f.contains("tell application id \"com.apple.Terminal\""))
        XCTAssertTrue(f.contains("if tty of t is \"/dev/ttys003\" then"))
        XCTAssertTrue(TerminalScripts.focusITerm(tty: "/dev/ttys004").contains("if tty of s is \"/dev/ttys004\" then"))
        let cmd = TerminalScripts.claudeLaunchCommand(repo: "/Users/a/my repo", promptPath: "/Users/a/.cache/kaito/prompts/RUN-1.txt")
        XCTAssertEqual(cmd, "cd '/Users/a/my repo' && claude \"$(cat '/Users/a/.cache/kaito/prompts/RUN-1.txt')\"")
        XCTAssertTrue(TerminalScripts.runInTerminal(cmd).contains("do script \"cd '/Users/a/my repo' && claude \\\"$(cat '/Users/a/.cache/kaito/prompts/RUN-1.txt')\\\"\""))
        XCTAssertTrue(TerminalScripts.runInITerm(cmd).contains("write text \"cd "))
        XCTAssertFalse(TerminalScripts.runInTerminal(cmd).contains("custom title"))
        XCTAssertFalse(TerminalScripts.runInITerm(cmd).contains("set name"))
        let tt = TerminalScripts.runInTerminal(cmd, title: "K-1 · \"Hola\"")
        XCTAssertTrue(tt.contains("set t to do script \"cd '/Users/a/my repo'"))
        XCTAssertTrue(tt.contains("set custom title of t to \"K-1 · \\\"Hola\\\"\""))
        XCTAssertTrue(TerminalScripts.runInITerm(cmd, title: "K-1 · Hola").contains("set name to \"K-1 · Hola\""))
        XCTAssertEqual(TerminalScripts.resolve("auto", itermRunning: true), "iterm")
        XCTAssertEqual(TerminalScripts.resolve("auto", itermRunning: false), "terminal")
        XCTAssertEqual(TerminalScripts.resolve("warp", itermRunning: true), "warp")
        XCTAssertEqual(TerminalScripts.resolve("ptyxis", itermRunning: false), "terminal")
    }

    func testClaudeSessionCommands() {
        let id = "123e4567-e89b-12d3-a456-426614174000"
        let nueva = TerminalScripts.claudeLaunchCommand(repo: "/r", promptPath: "/p.txt", session: ClaudeSession(id: id, resume: false))
        XCTAssertEqual(nueva, "cd '/r' && claude --session-id '\(id)' \"$(cat '/p.txt')\"")
        let retomada = TerminalScripts.claudeLaunchCommand(repo: "/r", promptPath: "/p.txt", session: ClaudeSession(id: id, resume: true))
        XCTAssertEqual(retomada, "cd '/r' && claude --resume '\(id)'")
        // un id que no es UUID nunca llega al shell
        XCTAssertEqual(JiraViews.claudeCommand(promptPath: "/p.txt", session: ClaudeSession(id: "x; rm -rf /", resume: true)),
                       "claude \"$(cat '/p.txt')\"")
    }

    func testTicketSessionsLookup() throws {
        let dir = NSTemporaryDirectory() + "kaito-ts-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: dir) }
        let projects = "\(dir)/projects", store = "\(dir)/ticket-sessions.json"
        let id = "123e4567-e89b-12d3-a456-426614174000"
        try FileManager.default.createDirectory(atPath: "\(projects)/-r", withIntermediateDirectories: true)
        try JSONFile.write(store, ["K-1": ["id": .string(id), "repo": "/r", "ts": 1]])
        // entrada sin transcript: no se retoma
        XCTAssertNil(TicketSessions.lookup(key: "K-1", repo: "/r", storePath: store, projectsDir: projects))
        FileManager.default.createFile(atPath: "\(projects)/-r/\(id).jsonl", contents: Data("{}".utf8))
        XCTAssertEqual(TicketSessions.lookup(key: "K-1", repo: "/r", storePath: store, projectsDir: projects),
                       ClaudeSession(id: id, resume: true))
        // otro repo o otra clave: no
        XCTAssertNil(TicketSessions.lookup(key: "K-1", repo: "/otro", storePath: store, projectsDir: projects))
        XCTAssertNil(TicketSessions.lookup(key: "K-2", repo: "/r", storePath: store, projectsDir: projects))
        // session(): retoma si procede; si no, crea y guarda una nueva
        XCTAssertEqual(TicketSessions.session(key: "K-1", repo: "/r", storePath: store, projectsDir: projects),
                       ClaudeSession(id: id, resume: true))
        let n = TicketSessions.session(key: "K-2", repo: "/r", storePath: store, projectsDir: projects)
        XCTAssertFalse(n.resume)
        XCTAssertTrue(TicketSessions.isUUID(n.id))
        XCTAssertEqual(JSONFile.read(store)?["K-2"]?["id"]?.string, n.id)
        XCTAssertEqual(JSONFile.read(store)?["K-1"]?["id"]?.string, id)
    }
}
