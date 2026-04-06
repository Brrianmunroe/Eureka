import Combine
import Foundation

enum IdeaActionState: String, Codable, Hashable {
    case recorded
    case synthesized
    case committed
    case saved_for_later
}

struct IdeaProject: Identifiable, Hashable, Codable {
    let id: UUID
    var title: String
    var summary: String
    var lastUpdated: Date
    var rawTranscript: String
    var summaryBullets: [String]?
    var gamePlanSteps: [String]?
    var recommendedNextMove: String?
    var nextMoveReason: String?
    var actionState: IdeaActionState
    var scheduledPlan: String?

    init(
        id: UUID = UUID(),
        title: String,
        summary: String,
        lastUpdated: Date = .now,
        rawTranscript: String,
        summaryBullets: [String]? = nil,
        gamePlanSteps: [String]? = nil,
        recommendedNextMove: String? = nil,
        nextMoveReason: String? = nil,
        actionState: IdeaActionState = .synthesized,
        scheduledPlan: String? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.lastUpdated = lastUpdated
        self.rawTranscript = rawTranscript
        self.summaryBullets = summaryBullets
        self.gamePlanSteps = gamePlanSteps
        self.recommendedNextMove = recommendedNextMove
        self.nextMoveReason = nextMoveReason
        self.actionState = actionState
        self.scheduledPlan = scheduledPlan
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        summary = try container.decode(String.self, forKey: .summary)
        lastUpdated = try container.decode(Date.self, forKey: .lastUpdated)
        rawTranscript = try container.decode(String.self, forKey: .rawTranscript)
        summaryBullets = try container.decodeIfPresent([String].self, forKey: .summaryBullets)
        gamePlanSteps = try container.decodeIfPresent([String].self, forKey: .gamePlanSteps)
        recommendedNextMove = try container.decodeIfPresent(String.self, forKey: .recommendedNextMove)
        nextMoveReason = try container.decodeIfPresent(String.self, forKey: .nextMoveReason)
        actionState = try container.decodeIfPresent(IdeaActionState.self, forKey: .actionState) ?? .synthesized
        scheduledPlan = try container.decodeIfPresent(String.self, forKey: .scheduledPlan)
    }

    enum CodingKeys: String, CodingKey {
        case id, title, summary, lastUpdated, rawTranscript
        case summaryBullets, gamePlanSteps, recommendedNextMove, nextMoveReason, actionState, scheduledPlan
    }
}

@MainActor
final class IdeaStore: ObservableObject {
    @Published private(set) var projects: [IdeaProject] = []
    @Published var loadError: String?
    @Published var saveError: String?
    @Published var deleteError: String?

    private static var storageURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ideas.json")
    }

    init() {
        loadFromDisk()
    }

    private func loadFromDisk() {
        loadError = nil
        let url = Self.storageURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            projects = []
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([IdeaProject].self, from: data)
            projects = decoded
        } catch {
            loadError = "We couldn't load your saved ideas. Tap Retry to try again."
            projects = []
        }
    }

    func retryLoad() {
        loadFromDisk()
    }

    private func saveToDisk() {
        saveError = nil
        let url = Self.storageURL
        do {
            let data = try JSONEncoder().encode(projects)
            try data.write(to: url)
        } catch {
            saveError = "We couldn't save your ideas. Your changes are safe for now—tap Retry to save."
        }
    }

    func retrySave() {
        saveToDisk()
    }

    func makeProject(fromSynthesisResult result: SynthesisResult) -> IdeaProject {
        let summary = result.summaryBullets.isEmpty
            ? result.transcript
            : result.summaryBullets.joined(separator: "\n")
        return IdeaProject(
            title: result.title,
            summary: summary,
            rawTranscript: result.transcript,
            summaryBullets: result.summaryBullets,
            gamePlanSteps: result.gamePlanSteps,
            recommendedNextMove: result.recommendedNextMove,
            nextMoveReason: result.nextMoveReason,
            actionState: .synthesized
        )
    }

    /// Inserts an already prepared project at the top of the drawer list and persists it.
    func insertProjectAtTop(_ project: IdeaProject) {
        projects.insert(project, at: 0)
        saveToDisk()
    }

    func addProject(fromSynthesisResult result: SynthesisResult) -> IdeaProject {
        let project = makeProject(fromSynthesisResult: result)
        insertProjectAtTop(project)
        return project
    }

    /// Creates an IdeaProject from raw transcript only (no synthesis).
    /// Used when synthesis fails and user chooses "Save raw notes anyway".
    func makeProjectFromRawNotes(transcript: String) -> IdeaProject {
        let sentences = transcript.split(separator: ".", omittingEmptySubsequences: false)
        let title = sentences.first
            .map { String($0.trimmingCharacters(in: .whitespaces)) }
            .map { $0.isEmpty ? "Untitled Idea" : $0 }
            ?? "Untitled Idea"
        let summary = sentences.prefix(2)
            .joined(separator: ". ")
            .trimmingCharacters(in: .whitespaces)
        let finalSummary = summary.isEmpty ? transcript : summary
        return IdeaProject(
            title: title,
            summary: finalSummary,
            rawTranscript: transcript,
            actionState: .saved_for_later
        )
    }

    func addProjectFromRawNotes(transcript: String) -> IdeaProject {
        let project = makeProjectFromRawNotes(transcript: transcript)
        insertProjectAtTop(project)
        return project
    }

    func updateProject(_ project: IdeaProject, withUpdatedSummary summary: String) {
        guard let index = projects.firstIndex(of: project) else { return }
        projects[index].summary = summary
        projects[index].lastUpdated = .now
        saveToDisk()
    }

    func updateProjectActionState(_ project: IdeaProject, actionState: IdeaActionState) {
        guard let index = projects.firstIndex(of: project) else { return }
        projects[index].actionState = actionState
        projects[index].lastUpdated = .now
        saveToDisk()
    }

    func updateProjectScheduledPlan(_ project: IdeaProject, scheduledPlan: String) {
        guard let index = projects.firstIndex(of: project) else { return }
        projects[index].scheduledPlan = scheduledPlan
        projects[index].actionState = .committed
        projects[index].lastUpdated = .now
        saveToDisk()
    }

    func deleteProject(_ project: IdeaProject) {
        guard let index = projects.firstIndex(of: project) else { return }
        deleteError = nil
        let removed = projects.remove(at: index)
        saveToDisk()
        if saveError != nil {
            projects.insert(removed, at: index)
            saveError = nil
            deleteError = "We couldn't delete this idea. Please try again."
        }
    }

    func clearDeleteError() {
        deleteError = nil
    }

    func clearSaveError() {
        saveError = nil
    }

    func clearLoadError() {
        loadError = nil
    }
}
