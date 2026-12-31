import SwiftUI

// The strip along the top of the window, and the titled cards under it.

/// Where you are, then what is useful from anywhere: search, light or dark,
/// the accent, settings, and freeing memory.
struct TopBar: View {
    let title: String
    let searches: Bool
    let engine: Engine
    @ObservedObject private var look = Look.shared
    @StateObject private var palette = Flag()
    @Environment(\.colorScheme) private var scheme

    /// Four of them, with the chosen one always among them.
    private var dots: [Accent] {
        let first = Array(Accent.allCases.prefix(4))
        return first.contains(look.accent) ? first : first.dropLast() + [look.accent]
    }

    var body: some View {
        HStack(spacing: 10) {
            if !Look.simple { HStack(spacing: 8) {
                Text(Edition.name).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
                Text(title).fontWeight(.semibold)
            }
            .font(.system(size: 12.5)).lineLimit(1).fixedSize()
            .accessibilityElement(children: .combine) }
            Spacer(minLength: 12)
            BoostGlassContainer(spacing: 10) { HStack(spacing: 10) {
            if searches { SearchField(engine: engine) }
            HStack(spacing: 4) {
            if !Look.simple {
            Button { look.appearance = scheme == .dark ? .light : .dark } label: {
                Image(systemName: scheme == .dark ? "sun.max" : "moon").font(.system(size: 13, weight: .medium)).frame(width: 22, height: 22)
            }
            .buttonStyle(QuietButtonStyle())
            .help(scheme == .dark ? "Light appearance" : "Dark appearance")
            .accessibilityLabel(scheme == .dark ? "Use the light appearance" : "Use the dark appearance")
            AccentPicker(accents: dots)
            }
            Button { palette.on.toggle() } label: {
                Image(systemName: "paintpalette").font(.system(size: 13, weight: .medium)).frame(width: 22, height: 22)
            }
            .buttonStyle(QuietButtonStyle())
            .help("Themes and colors").accessibilityLabel("Themes and colors")
            .popover(isPresented: $palette.on, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Material").font(.system(size: 12, weight: .semibold))
                    FinishPicker()
                    Text("Theme").font(.system(size: 12, weight: .semibold))
                    ThemePicker()
                    Text("Accent color").font(.system(size: 12, weight: .semibold))
                    AccentPicker()
                }
                .padding(16)
            }
            if !Look.simple {
            Button { Feedback.shared.show() } label: {
                Image(systemName: "bubble.left").font(.system(size: 13, weight: .medium)).frame(width: 22, height: 22)
            }
            .buttonStyle(QuietButtonStyle())
            .help("Report a problem or an idea").accessibilityLabel("Report a problem or an idea")
            Button { AppWindows.showSettings() } label: {
                Image(systemName: "gearshape").font(.system(size: 13, weight: .medium)).frame(width: 22, height: 22)
            }
            .buttonStyle(QuietButtonStyle())
            .help("Settings").accessibilityLabel("Settings")
            }
            }
            .padding(.horizontal, 8).frame(height: 34)
            .modifier(ControlGlass(shape: Key()))
            FreeMemoryButton(engine: engine)
            } }
        }
        .padding(.horizontal, 18).frame(height: 56)
        .background(DragStrip())
    }
}

// The two pieces of the bar that follow the engine.
private struct FreeMemoryButton: View {
    @ObservedObject var engine: Engine

    var body: some View {
        Button { if engine.busy == nil { engine.freeMemory() } } label: {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill").boostPulse(active: engine.busy != nil)
                Text(engine.busy ?? "Free Memory").lineLimit(1)
            }
        }
        .buttonStyle(HeroButtonStyle(busy: engine.busy != nil))
        .keyboardShortcut(.return, modifiers: .command)
        .allowsHitTesting(engine.busy == nil)
        .accessibilityLabel("Free memory without closing anything")
        .help("Reclaims idle memory without closing apps. Stops on its own if your Mac starts paging to disk.")
    }
}

private struct SearchField: View {
    @ObservedObject var engine: Engine
    // Its outline follows the material.
    @ObservedObject private var look = Look.shared

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium))
            TextField("Search apps", text: $engine.search).textFieldStyle(.plain).font(.system(size: 12.5)).frame(width: 110)
            if !engine.search.isEmpty {
                Button { engine.search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, 13).frame(height: 34)
        .modifier(ControlGlass(shape: Key()))
    }
}

/// A card with an icon tile, a title and a line under it.
struct Panel<Trailing: View, Content: View>: View {
    let symbol: String
    let title: String
    let subtitle: String
    var tint: Color?
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.brand)
                    .frame(width: 30, height: 30)
                    .background(Color.brand.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 14, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                trailing
            }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .boostSurface(cornerRadius: Radius.medium + 2, tint: tint)
    }
}

/// The largest apps, each as a bar against the largest of them.
struct BiggestApps: View {
    @ObservedObject var engine: Engine

    var body: some View {
        let top = engine.items.filter { $0.category != .system && $0.rssKnown }.sorted { $0.rssBytes > $1.rssBytes }.prefix(5)
        let most = Double(max(1, top.first?.rssBytes ?? 1))
        Panel(symbol: "square.stack.3d.up", title: "Biggest apps", subtitle: "Compressed memory included") { EmptyView() } content: {
            VStack(spacing: 0) {
                ForEach(Array(top.enumerated()), id: \.element.id) { i, item in
                    HStack(spacing: 9) {
                        if let icon = IconCache.icon(for: item) {
                            Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                        } else {
                            Image(systemName: item.category.symbol).font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 20)
                        }
                        Text(item.name).font(.system(size: 12, weight: .semibold)).lineLimit(1).frame(width: 72, alignment: .leading)
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.1))
                                .overlay(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 3).fill(i == 0 ? (Look.current == .amber ? Color.coral1 : Color.amber1) : Color.brand)
                                        .frame(width: max(4, geo.size.width * Double(item.rssBytes) / most))
                                }
                        }
                        .frame(height: 7)
                        Text(fmtBytes(item.rssBytes)).font(.figure(11, .semibold))
                            .lineLimit(1).fixedSize().frame(width: 62, alignment: .trailing)
                    }
                    .frame(maxHeight: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// One slice of a tall card made of list rows, so a long list still scrolls
/// row by row and only the visible part is drawn.
struct CardSlice: View {
    var top = false
    var bottom = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let r = Radius.medium + 2
        let shape = UnevenRoundedRectangle(topLeadingRadius: top ? r : 0, bottomLeadingRadius: bottom ? r : 0,
                                           bottomTrailingRadius: bottom ? r : 0, topTrailingRadius: top ? r : 0, style: .continuous)
        // Plain, not frosted: list rows are not told when they are scrolled, so
        // each would keep showing the cloth from where it used to be.
        shape.fill(Color.card)
            .overlay(alignment: .top) { if !top { Rectangle().fill(Color.primary.opacity(0.055)).frame(height: 1) } }
            .background {
                // Drawn past the rows above and below, so the shadow has no seams.
                Lift(shape: shape).padding(.top, top ? 0 : -40).padding(.bottom, bottom ? 0 : -40)
            }
            .overlay {
                HStack { edge; Spacer(minLength: 0); edge }.padding(.top, top ? r : 0).padding(.bottom, bottom ? r : 0)
            }
            .padding(.horizontal, 18)
            .clipped()
            // Clipping hides the part over the other rows but still lets it catch
            // the mouse, and then a row could only be reached near its top.
            .allowsHitTesting(false)
    }

    private var edge: some View { Rectangle().fill(Color.primary.opacity(scheme == .dark ? 0.09 : 0.08)).frame(width: 1) }
}

/// A line that says how things are, with a coloured dot.
struct StatusPill: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(.system(size: 11.5, weight: .medium)).lineLimit(1)
        }
        .padding(.horizontal, 11).frame(height: 26)
        .modifier(ControlGlass(shape: Key()))
        .accessibilityElement(children: .combine)
    }
}
