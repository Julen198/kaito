import Foundation

/// Sesión de Claude Code asociada a un ticket: `resume` = retomar una existente; si no, se crea con ese id.
public struct ClaudeSession: Equatable, Sendable {
    public let id: String
    public let resume: Bool

    public init(id: String, resume: Bool) {
        self.id = id
        self.resume = resume
    }
}

/// Mapa clave de ticket → {id, repo, ts} (ticket-sessions.json) para reabrir la misma conversación de Claude.
public enum TicketSessions {
    /// El id acaba en un comando de shell: solo se admite un UUID.
    public static func isUUID(_ s: String) -> Bool {
        UUID(uuidString: s) != nil
    }

    /// ¿Existe `<projectsDir>/*/<id>.jsonl`? (Claude guarda la conversación en una subcarpeta por repo.)
    public static func transcriptExists(id: String, projectsDir: String) -> Bool {
        guard isUUID(id) else { return false }
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(atPath: projectsDir) else { return false }
        return dirs.contains { fm.fileExists(atPath: "\(projectsDir)/\($0)/\(id).jsonl") }
    }

    /// Sesión a retomar si hay entrada con el mismo repo y la conversación sigue en disco; si no, nil.
    public static func lookup(key: String, repo: String, storePath: String, projectsDir: String) -> ClaudeSession? {
        guard let e = JSONFile.read(storePath)?[key],
              let id = e["id"]?.string, isUUID(id),
              e["repo"]?.string == repo,
              transcriptExists(id: id, projectsDir: projectsDir) else { return nil }
        return ClaudeSession(id: id, resume: true)
    }

    /// Sesión para lanzar: retoma la existente o crea una nueva y la guarda (fallos al guardar se ignoran).
    public static func session(key: String, repo: String, storePath: String, projectsDir: String,
                               now: Date = Date()) -> ClaudeSession {
        if let s = lookup(key: key, repo: repo, storePath: storePath, projectsDir: projectsDir) { return s }
        let id = UUID().uuidString.lowercased()
        var map = JSONFile.read(storePath)?.object ?? [:]
        map[key] = .object([
            "id": .string(id),
            "repo": .string(repo),
            "ts": .number((now.timeIntervalSince1970 * 1000).rounded()),
        ])
        try? JSONFile.write(storePath, .object(map))
        return ClaudeSession(id: id, resume: false)
    }
}
