import SwiftUI
import AppKit

struct ModelView: View {
    @ObservedObject var engine: ModelEngine

    var body: some View {
        content
            .boostBottomBar {
                if !engine.items.isEmpty {
                    BoardBar(chosen: engine.selection.isEmpty ? nil : "\(engine.selectedItems.count) chosen, \(fmtSize(engine.selectedBytes))",
                             hint: "Click what you want to move", action: engine.trashing ? "Moving…" : "Move to Trash",
                             busy: engine.trashing || engine.scanning, go: { engine.confirming = true }) {
                        let all = engine.selection.count == engine.items.count
                        Button(all ? "Choose None" : "Choose All") { engine.setAll(!all) }.boostButton()
                    }
                }
            }
        .boostBackdrop()
        .overlay(alignment: .bottom) {
            if let report = engine.report {
                Toast(text: report).padding(.bottom, 56)
            }
        }
        .animation(.spring(duration: 0.3, bounce: 0), value: engine.report)
        .confirmationDialog(
            "Move \(engine.selectedItems.count) model\(engine.selectedItems.count == 1 ? "" : "s") to the Trash?",
            isPresented: $engine.confirming
        ) {
            Button("Move to Trash") { engine.moveToTrash() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(question)
        }
        // No .onAppear scan. The user starts it.
    }

    // Built in steps: older compilers give up on it as one expression.
    private var question: String {
        let size: String = fmtSize(engine.selectedBytes)
        var text = "\(size) comes back once the Trash is emptied. "
        text += "Models are downloaded, not built, so using one again means downloading about \(size) again. "
        text += "They go to the Trash, so you can put them back from there. Each one is checked again just before it moves."
        if engine.selectionHasOllama { text += " Close Ollama first if a model is downloading." }
        return text
    }

    // MARK: - Board

    private var items: [BoardItem] {
        engine.items.map { item in
            let kind: String = item.kind == .model ? "" : " \(item.kind.title.lowercased())"
            let facts: [String?] = [item.source.title + kind, ModelScan.ageText(for: item), ModelScan.sharedText(for: item)]
            return BoardItem(id: item.id, name: item.name,
                      detail: facts.compactMap { $0 }.joined(separator: ". "),
                      bytes: item.bytes, picture: .symbol(item.kind == .model ? "cpu" : "tray.full"), path: item.url.path)
        }
    }

    private var subtitle: String {
        var s = "Using a removed model again means downloading it again."
        if engine.ollamaDownloading {
            s += " Ollama looks to be downloading, so its models stay until it ends."
        } else if engine.hasOllama {
            s += " Ollama models share files, so each size is what removing that one frees."
        }
        if engine.skippedRecent > 0 { s += " \(engine.skippedRecent) left out, changed in the last minute." }
        if engine.skippedMalformed > 0 { s += " \(engine.skippedMalformed) could not be read and stay." }
        return s
    }

    @ViewBuilder private var content: some View {
        if !engine.hasScanned && !engine.scanning {
            intro
        } else if engine.scanning && engine.items.isEmpty {
            BoardWaiting(text: "Looking for AI models…")
        } else if engine.items.isEmpty {
            EmptyStateView(symbol: "cpu", title: "No AI models found",
                           detail: "Boost looks where Ollama, Hugging Face and LM Studio keep theirs.") {
                RescanButton(busy: engine.scanning) { DiskSpaceScan.run() }
            }
        } else {
            Board(title: "\(fmtSize(engine.totalBytes)) in AI models", subtitle: subtitle, items: items, selection: engine.selection,
                  color: DiskSection.aiModels.color, click: { id in engine.items.first { $0.id == id }.map(engine.toggle) }) {
                RescanButton(busy: engine.scanning || engine.trashing) { DiskSpaceScan.run() }
            }
        }
    }

    /// What the tab shows until the user starts a scan.
    private var intro: some View {
        EmptyStateView(
            symbol: "cpu",
            title: "See the AI models on your Mac",
            detail: "Boost looks for models downloaded by Ollama, Hugging Face and LM Studio, "
                + "all inside your home folder. It reads names, sizes and dates only. "
                + "Nothing leaves your Mac."
        ) {
            Text("Models are downloaded, not built, so removing one means downloading it again. "
                 + "Nothing is moved until you pick models and confirm. Moved models go to the Trash.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)

            Button {
                DiskSpaceScan.run()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                    Text("Scan").fontWeight(.semibold)
                }
                .frame(minWidth: 120)
                .padding(.vertical, 5)
            }
            .boostProminentButton()
            .controlSize(.large)
            .padding(.top, 4)
        }
    }
}
