// Adapted from jamesrochabrun/AgentHub, app/modules/AgentHubCore/Sources/AgentHub/UI/SessionHoverPreviewCard.swift at d552dcf70237f5c95fc412c0248c9658372183e5.
// MIT. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
// Show safe project context, with no path, raw draft text or GitHub lookups.
import SwiftUI
import DemoModel

struct SessionHoverPreviewCard: View {
  let preview: ProjectLink
  let task: ProjectTask
  let hasDraft: Bool
  let account: String
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(preview.label)
          .font(.body.weight(.semibold))
          .foregroundStyle(.primary)
          .lineLimit(1)

        Spacer(minLength: 12)

        Text(hasDraft ? "Draft" : "Project")
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize()
      }

      if hasDraft {
        let firstMessage = task.rawValue
        Text(firstMessage)
          .font(.subheadline)
          .foregroundStyle(.primary.opacity(0.85))
          .lineLimit(4)
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
      }

      Divider()

      VStack(alignment: .leading, spacing: 6) {
        SessionHoverPreviewDetailRow(icon: "folder", text: preview.provider ?? (preview.folder == nil ? "Linked chat" : "Local folder"))

        SessionHoverPreviewDetailRow(icon:"person.crop.circle",text:account)
        SessionHoverPreviewDetailRow(icon:"text.bubble",text:preview.thread == nil ? "New chat" : "Existing chat")
      }
    }.padding(14).frame(width:269)
  }
}

struct SessionHoverPreviewDetailRow: View {
  let icon: String
  let text: String

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: icon)
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(.secondary)
        .frame(width: 12, height: 12)

      Text(text)
        .font(.callout)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .truncationMode(.middle)
    }
  }
}
