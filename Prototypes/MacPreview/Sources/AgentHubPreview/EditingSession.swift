import Observation
import DemoModel

/// Forms are kept only in process memory. They can survive a trip to Finder
/// or the browser. No confirmation, destructive action or token is resumed.
@MainActor @Observable final class EditingSession {
    var title = ""
    var folder = ""
    var chat = ""
    var severalFolders = false
    private(set) var pastedPaths = ""
    private(set) var pasteTooLarge = false
    private(set) var pathsVersion = 0

    // Keep a rejected paste from accidentally submitting the previous contents.
    func setPaths(_ value: String) {
        guard value.utf8.count <= FolderBatch.byteLimit else {
            pasteTooLarge = true
            pathsVersion &+= 1
            return
        }
        pastedPaths = value
        pasteTooLarge = false
    }
    var checked:Set<String> = []
    var search = ""
    var perProject = true
    var edit:AccountLabel?
    var adding = false
    var bulk = false
    private var nickname = ""
    private var list = ""
    private var workspaceText = ""
    enum LabelField:Hashable { case nickname, list, workspace }
    private var rejected = Set<LabelField>()
    private(set) var fieldVersion = 0
    var rejectedLabel:Bool {
        bulk ? rejected.contains(.list) : !rejected.isDisjoint(with:[.nickname,.workspace])
    }
    var name:String {
        get { bulk ? list : nickname }
        set { setLabel(newValue,field:bulk ? .list : .nickname) }
    }
    var workspace:String {
        get { workspaceText }
        set { setLabel(newValue,field:.workspace) }
    }
    func setLabel(_ value:String,field:LabelField) {
        guard value.utf8.count <= (field == .list ? 8192 : 300) else {
            rejected.insert(field)
            fieldVersion &+= 1
            return
        }
        rejected.remove(field)
        switch field {
        case .list: list = value
        case .nickname: nickname = value
        case .workspace: workspaceText = value
        }
    }
    func keepLabel() {
        if bulk { rejected.remove(.list) }
        else { rejected.subtract([.nickname,.workspace]) }
    }

    init(_ dialog:Dialog? = nil) {
        if case .addFolders = dialog { severalFolders = true }
        if case .editShortcut(let original) = dialog {
            title = original.label
            folder = original.folder ?? ""
            chat = original.thread.map { "codex://threads/" + $0.uuidString.lowercased() } ?? ""
        }
    }
    func finishLabel() {
        edit = nil
        adding = false
        bulk = false
        list = ""
        nickname = ""
        workspaceText = ""
        rejected.removeAll()
    }
}
