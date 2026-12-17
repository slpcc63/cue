import CueDomain
import SwiftUI

/// Explains a leave plan: the event, the place and commute, the prep buffer,
/// the wake-up runway, and the times they produce.
struct WhyView: View {
    let plan: LeavePlan
    let text: TimeText
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(WhyExplanation.sections(for: plan, text: text)) { section in
                    Section {
                        ForEach(section.rows) { row in
                            LabeledContent(row.label, value: row.value)
                                .monospacedDigit()
                        }
                    } header: {
                        Text(section.title)
                    } footer: {
                        if let note = section.note { Text(note) }
                    }
                }
            }
            .navigationTitle("Why?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
