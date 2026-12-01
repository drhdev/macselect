import MacselectModel
import MacselectTestSupport
import SwiftUI

/// The rule as a sentence with pop-up fields instead of a form (concept §6.3):
/// "Back up [the newest ▾] [1] file(s) in [Enpass Exports ▾] whose name [ends with ▾] [.json]".
/// Every change is applied at once as one undo step; text fields apply on Return or when focus leaves.
struct RuleSentenceEditor: View {
    let node: RuleNode

    @Environment(EditorModel.self) private var editor
    @Environment(AppModel.self) private var appModel
    @Environment(\.services) private var services
    @State private var conditionText = ""
    @FocusState private var isConditionFocused: Bool

    /// The kinds of `Rule.Selection` without their numbers.
    enum SelectionKind: Hashable, CaseIterable {
        case newest
        case all
        case modifiedWithin
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            SentenceFlowLayout {
                Text("Back up", bundle: .module)
                selectionPicker
                selectionDetail
                Text("in", bundle: .module)
                folderMenu
                Text("whose name", bundle: .module)
                conditionPicker
                conditionField
            }
            Toggle(isOn: binding(\.recursive)) {
                Text("Include subfolders", bundle: .module)
            }
            Picker(selection: binding(\.sortKey)) {
                Text("Date modified", bundle: .module).tag(Rule.SortKey.modificationDate)
                Text("Date created", bundle: .module).tag(Rule.SortKey.creationDate)
            } label: {
                Text("Newest by", bundle: .module)
            }
            freshnessWarning
        }
        .onAppear { conditionText = condition.text }
        .onChange(of: node.rule) {
            if !isConditionFocused { conditionText = condition.text }
        }
    }

    // MARK: Selection

    private var selectionPicker: some View {
        Picker(selection: selectionKind) {
            Text("the newest", bundle: .module).tag(SelectionKind.newest)
            Text("all", bundle: .module).tag(SelectionKind.all)
            Text("the files changed within", bundle: .module).tag(SelectionKind.modifiedWithin)
        } label: {
            Text("Which files", bundle: .module)
        }
        .labelsHidden()
        .fixedSize()
    }

    @ViewBuilder private var selectionDetail: some View {
        switch node.rule.selection {
        case .newest(let count):
            numberField(count, label: LocalizedStringResource("Number of files", bundle: .macselectUI)) {
                .newest(max(1, $0))
            }
            Text("file(s)", bundle: .module)
        case .all:
            Text("matching files", bundle: .module)
        case .modifiedWithin(let days):
            numberField(days, label: LocalizedStringResource("Number of days", bundle: .macselectUI)) {
                .modifiedWithin(days: max(1, $0))
            }
            Text("days", bundle: .module)
        }
    }

    private func numberField(
        _ value: Int, label: LocalizedStringResource, makeSelection: @escaping (Int) -> Rule.Selection
    ) -> some View {
        TextField(
            value: Binding {
                value
            } set: { newValue in
                var rule = node.rule
                rule.selection = makeSelection(newValue)
                commit(rule)
            }, format: .number
        ) {
            Text(label)
        }
        .editsText()
        .labelsHidden()
        .frame(width: 48)
        .multilineTextAlignment(.trailing)
        .accessibilityLabel(Text(label))
    }

    private var selectionKind: Binding<SelectionKind> {
        Binding {
            switch node.rule.selection {
            case .newest: .newest
            case .all: .all
            case .modifiedWithin: .modifiedWithin
            }
        } set: { kind in
            var rule = node.rule
            switch kind {
            case .newest: rule.selection = .newest(1)
            case .all: rule.selection = .all
            case .modifiedWithin: rule.selection = .modifiedWithin(days: 7)
            }
            commit(rule)
        }
    }

    // MARK: Folder

    private var folderMenu: some View {
        Menu {
            Button {
                var rule = node.rule
                rule.source = SourceRef(url: editor.sourceLocation, home: services.paths.userHome)
                commit(rule)
            } label: {
                Text("Use the Folder Shown on the Left", bundle: .module)
            }
            Button {
                editor.targetSelection = [node.id]
                editor.showTargetSelectionInSource(home: services.paths.userHome)
            } label: {
                Text("Show in Source", bundle: .module)
            }
        } label: {
            Text(verbatim: node.rule.source.displayName)
        }
        .fixedSize()
        .accessibilityLabel(Text("Folder", bundle: .module))
        .accessibilityValue(Text(verbatim: node.rule.source.path))
        .help(Text(verbatim: node.rule.source.path))
    }

    // MARK: Name condition

    private var condition: RuleNameCondition {
        RuleNameCondition(patterns: node.rule.patterns, syntax: node.rule.syntax)
    }

    private var conditionPicker: some View {
        Picker(
            selection: Binding {
                condition.match
            } set: { match in
                applyCondition(RuleNameCondition(match: match, text: conditionText))
            }
        ) {
            Text("ends with", bundle: .module).tag(RuleNameCondition.Match.endsWith)
            Text("begins with", bundle: .module).tag(RuleNameCondition.Match.beginsWith)
            Text("contains", bundle: .module).tag(RuleNameCondition.Match.contains)
            Text("matches the pattern", bundle: .module).tag(RuleNameCondition.Match.matchesPattern)
            Text("matches the regular expression", bundle: .module).tag(RuleNameCondition.Match.matchesRegex)
        } label: {
            Text("Name condition", bundle: .module)
        }
        .labelsHidden()
        .fixedSize()
    }

    private var conditionField: some View {
        TextField(text: $conditionText, prompt: Text(verbatim: ".json")) {
            Text("Name", bundle: .module)
        }
        .editsText()
        .labelsHidden()
        .frame(minWidth: 80, maxWidth: 160)
        .focused($isConditionFocused)
        .onSubmit(commitConditionText)
        .onChange(of: isConditionFocused) { _, focused in
            if !focused { commitConditionText() }
        }
        .accessibilityLabel(Text("Name", bundle: .module))
        .help(Text("Separate several values with commas.", bundle: .module))
    }

    private func commitConditionText() {
        applyCondition(RuleNameCondition(match: condition.match, text: conditionText))
    }

    private func applyCondition(_ newCondition: RuleNameCondition) {
        var rule = node.rule
        newCondition.apply(to: &rule)
        commit(rule)
    }

    // MARK: Freshness

    private var freshnessWarning: some View {
        HStack(spacing: Spacing.extraSmall) {
            Toggle(
                isOn: Binding {
                    node.rule.maxAgeDays != nil
                } set: { isOn in
                    var rule = node.rule
                    rule.maxAgeDays = isOn ? (rule.maxAgeDays ?? 30) : nil
                    commit(rule)
                }
            ) {
                Text("Warn if older than", bundle: .module)
            }
            if let days = node.rule.maxAgeDays {
                TextField(
                    value: Binding {
                        days
                    } set: { newValue in
                        var rule = node.rule
                        rule.maxAgeDays = max(1, newValue)
                        commit(rule)
                    }, format: .number
                ) {
                    Text("Maximum age in days", bundle: .module)
                }
                .editsText()
                .labelsHidden()
                .frame(width: 48)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(Text("Maximum age in days", bundle: .module))
                Text("days", bundle: .module)
            }
        }
    }

    // MARK: Commit

    private func binding<Value>(_ keyPath: WritableKeyPath<Rule, Value>) -> Binding<Value> {
        Binding {
            node.rule[keyPath: keyPath]
        } set: { newValue in
            var rule = node.rule
            rule[keyPath: keyPath] = newValue
            commit(rule)
        }
    }

    private func commit(_ rule: Rule) {
        guard rule != node.rule else { return }
        var updated = node
        updated.rule = rule
        do {
            try editor.replaceTargetNode(.rule(updated), using: services.treeEditor)
        } catch {
            appModel.presentedError = error
        }
    }
}

#Preview {
    let editor = EditorModel.targetPreview(SampleCollections.enpass, selectFirst: .rule)
    if case .rule(let node) = editor.selectedTargetNode {
        Form {
            RuleSentenceEditor(node: node)
        }
        .formStyle(.grouped)
        .targetPreviewEnvironment(editor)
        .frame(width: 320, height: 320)
    }
}
