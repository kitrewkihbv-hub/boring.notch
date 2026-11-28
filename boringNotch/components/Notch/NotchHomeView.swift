//
//  NotchHomeView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-18.
//  Modified by Harsh Vardhan Goswami & Richard Kunkli & Mustafa Ramadan
//

import Combine
import Defaults
import SwiftUI

// MARK: - Music Player Components

struct MusicPlayerView: View {
    @EnvironmentObject var vm: BoringViewModel
    let albumArtNamespace: Namespace.ID

    var body: some View {
        HStack {
            AlbumArtView(vm: vm, albumArtNamespace: albumArtNamespace).padding(.all, 5)
            MusicControlsView().drawingGroup().compositingGroup()
        }
    }
}

struct AlbumArtView: View {
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var vm: BoringViewModel
    let albumArtNamespace: Namespace.ID

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if Defaults[.lightingEffect] {
                albumArtBackground
            }
            albumArtButton
        }
    }

    private var albumArtBackground: some View {
        Image(nsImage: musicManager.albumArt)
            .resizable()
            .clipped()
            .clipShape(
                RoundedRectangle(
                    cornerRadius: Defaults[.cornerRadiusScaling]
                        ? MusicPlayerImageSizes.cornerRadiusInset.opened
                        : MusicPlayerImageSizes.cornerRadiusInset.closed)
            )
            .aspectRatio(1, contentMode: .fit)
            .scaleEffect(x: 1.3, y: 1.4)
            .rotationEffect(.degrees(92))
            .blur(radius: 40)
            .opacity(musicManager.isPlaying ? 0.5 : 0)
    }

    private var albumArtButton: some View {
        ZStack {
            Button {
                musicManager.openMusicApp()
            } label: {
                ZStack(alignment:.bottomTrailing) {
                    albumArtImage
                    appIconOverlay
                }
            }
            .buttonStyle(PlainButtonStyle())
            .scaleEffect(musicManager.isPlaying ? 1 : 0.85)
            
            albumArtDarkOverlay
        }
    }

    private var albumArtDarkOverlay: some View {
        Rectangle()
            .aspectRatio(1, contentMode: .fit)
            .foregroundColor(Color.black)
            .opacity(musicManager.isPlaying ? 0 : 0.8)
            .blur(radius: 50)
    }
                

    private var albumArtImage: some View {
        Image(nsImage: musicManager.albumArt)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
            .clipped()
            .clipShape(
                RoundedRectangle(
                    cornerRadius: Defaults[.cornerRadiusScaling]
                        ? MusicPlayerImageSizes.cornerRadiusInset.opened
                        : MusicPlayerImageSizes.cornerRadiusInset.closed)
            )
    }

    @ViewBuilder
    private var appIconOverlay: some View {
        if vm.notchState == .open && !musicManager.usingAppIconForArtwork {
            AppIcon(for: musicManager.bundleIdentifier ?? "com.apple.Music")
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 30, height: 30)
                .offset(x: 10, y: 10)
                .transition(.scale.combined(with: .opacity))
                .zIndex(2)
        }
    }
}

struct MusicControlsView: View {
    @ObservedObject var musicManager = MusicManager.shared
        @EnvironmentObject var vm: BoringViewModel
        @ObservedObject var webcamManager = WebcamManager.shared
    @State private var sliderValue: Double = 0
    @State private var dragging: Bool = false
    @State private var lastDragged: Date = .distantPast
    @Default(.musicControlSlots) private var slotConfig
    @Default(.musicControlSlotLimit) private var slotLimit

    var body: some View {
        VStack(alignment: .leading) {
            songInfoAndSlider
            slotToolbar
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var songInfoAndSlider: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 4) {
                songInfo(width: geo.size.width)
                musicSlider
            }
        }
        .padding(.top, 10)
        .padding(.leading, 5)
    }

    private func songInfo(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MarqueeText(
                $musicManager.songTitle, font: .headline, nsFont: .headline, textColor: .white,
                frameWidth: width)
            MarqueeText(
                $musicManager.artistName,
                font: .headline,
                nsFont: .headline,
                textColor: Defaults[.playerColorTinting]
                    ? Color(nsColor: musicManager.avgColor)
                        .ensureMinimumBrightness(factor: 0.6) : .gray,
                frameWidth: width
            )
            .fontWeight(.medium)
            if Defaults[.enableLyrics] {
                TimelineView(.animation(minimumInterval: 0.25)) { timeline in
                    let currentElapsed: Double = {
                        guard musicManager.isPlaying else { return musicManager.elapsedTime }
                        let delta = timeline.date.timeIntervalSince(musicManager.timestampDate)
                        let progressed = musicManager.elapsedTime + (delta * musicManager.playbackRate)
                        return min(max(progressed, 0), musicManager.songDuration)
                    }()
                    let line: String = {
                        if musicManager.isFetchingLyrics { return "Loading lyrics…" }
                        if !musicManager.syncedLyrics.isEmpty {
                            return musicManager.lyricLine(at: currentElapsed)
                        }
                        let trimmed = musicManager.currentLyrics.trimmingCharacters(in: .whitespacesAndNewlines)
                        return trimmed.isEmpty ? "No lyrics found" : trimmed.replacingOccurrences(of: "\n", with: " ")
                    }()
                    let isPersian = line.unicodeScalars.contains { scalar in
                        let v = scalar.value
                        return v >= 0x0600 && v <= 0x06FF
                    }
                    MarqueeText(
                        .constant(line),
                        font: .subheadline,
                        nsFont: .subheadline,
                        textColor: musicManager.isFetchingLyrics ? .gray.opacity(0.7) : .gray,
                        frameWidth: width
                    )
                    .font(isPersian ? .custom("Vazirmatn-Regular", size: NSFont.preferredFont(forTextStyle: .subheadline).pointSize) : .subheadline)
                    .lineLimit(1)
                    .opacity(musicManager.isPlaying ? 1 : 0)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private var musicSlider: some View {
        TimelineView(.animation(minimumInterval: musicManager.playbackRate > 0 ? 0.1 : nil)) { timeline in
            MusicSliderView(
                sliderValue: $sliderValue,
                duration: $musicManager.songDuration,
                lastDragged: $lastDragged,
                color: musicManager.avgColor,
                dragging: $dragging,
                currentDate: timeline.date,
                timestampDate: musicManager.timestampDate,
                elapsedTime: musicManager.elapsedTime,
                playbackRate: musicManager.playbackRate,
                isPlaying: musicManager.isPlaying
            ) { newValue in
                MusicManager.shared.seek(to: newValue)
            }
            .padding(.top, 5)
            .frame(height: 36)
        }
    }

    private var slotToolbar: some View {
        let slots = activeSlots
        return HStack(spacing: 6) {
            ForEach(Array(slots.enumerated()), id: \.offset) { index, slot in
                slotView(for: slot)
                    .frame(alignment: .center)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var activeSlots: [MusicControlButton] {
        let sanitizedLimit = min(
            max(slotLimit, MusicControlButton.minSlotCount),
            MusicControlButton.maxSlotCount
        )
        let padded = slotConfig.padded(to: sanitizedLimit, filler: .none)
        let result = Array(padded.prefix(sanitizedLimit))
        // If calendar and camera are both visible alongside music, hide the edge slots
        let shouldHideEdges = Defaults[.showCalendar] && Defaults[.showMirror] && webcamManager.cameraAvailable && vm.isCameraExpanded
        if shouldHideEdges && result.count >= 5 {
            return Array(result.dropFirst().dropLast())
        }

        return result
    }

    @ViewBuilder
    private func slotView(for slot: MusicControlButton) -> some View {
        switch slot {
        case .shuffle:
            HoverButton(icon: "shuffle", iconColor: musicManager.isShuffled ? .red : .primary, scale: .medium) {
                MusicManager.shared.toggleShuffle()
            }
        case .previous:
            HoverButton(icon: "backward.fill", scale: .medium) {
                MusicManager.shared.previousTrack()
            }
        case .playPause:
            HoverButton(icon: musicManager.isPlaying ? "pause.fill" : "play.fill", scale: .large) {
                MusicManager.shared.togglePlay()
            }
        case .next:
            HoverButton(icon: "forward.fill", scale: .medium) {
                MusicManager.shared.nextTrack()
            }
        case .repeatMode:
            HoverButton(icon: repeatIcon, iconColor: repeatIconColor, scale: .medium) {
                MusicManager.shared.toggleRepeat()
            }
        case .volume:
            VolumeControlView()
        case .favorite:
            FavoriteControlButton()
        case .goBackward:
            HoverButton(icon: "gobackward.15", scale: .medium) {
                MusicManager.shared.skip(seconds: -15)
            }
        case .goForward:
            HoverButton(icon: "goforward.15", scale: .medium) {
                MusicManager.shared.skip(seconds: 15)
            }
        case .none:
            Color.clear.frame(height: 1)
        }
    }

    private var repeatIcon: String {
        switch musicManager.repeatMode {
        case .off:
            return "repeat"
        case .all:
            return "repeat"
        case .one:
            return "repeat.1"
        }
    }

    private var repeatIconColor: Color {
        switch musicManager.repeatMode {
        case .off:
            return .primary
        case .all, .one:
            return .red
        }
    }
}

struct FavoriteControlButton: View {
    @ObservedObject var musicManager = MusicManager.shared

    var body: some View {
        HoverButton(icon: iconName, iconColor: iconColor, scale: .medium) {
            MusicManager.shared.toggleFavoriteTrack()
        }
        .disabled(!musicManager.canFavoriteTrack)
        .opacity(musicManager.canFavoriteTrack ? 1 : 0.35)
    }

    private var iconName: String {
        musicManager.isFavoriteTrack ? "heart.fill" : "heart"
    }

    private var iconColor: Color {
        musicManager.isFavoriteTrack ? .red : .primary
    }
}

private extension Array where Element == MusicControlButton {
    func padded(to length: Int, filler: MusicControlButton) -> [MusicControlButton] {
        if count >= length { return self }
        return self + Array(repeating: filler, count: length - count)
    }
}

// MARK: - Volume Control View

struct VolumeControlView: View {
    @ObservedObject var musicManager = MusicManager.shared
    @State private var volumeSliderValue: Double = 0.5
    @State private var dragging: Bool = false
    @State private var showVolumeSlider: Bool = false
    @State private var lastVolumeUpdateTime: Date = Date.distantPast
    private let volumeUpdateThrottle: TimeInterval = 0.1
    
    var body: some View {
        HStack(spacing: 4) {
            Button(action: {
                if musicManager.volumeControlSupported {
                    withAnimation(.easeInOut(duration: 0.12)) {
                        showVolumeSlider.toggle()
                    }
                }
            }) {
                Image(systemName: volumeIcon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(musicManager.volumeControlSupported ? .white : .gray)
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(!musicManager.volumeControlSupported)
            .frame(width: 24)

            if showVolumeSlider && musicManager.volumeControlSupported {
                CustomSlider(
                    value: $volumeSliderValue,
                    range: 0.0...1.0,
                    color: .white,
                    dragging: $dragging,
                    lastDragged: .constant(Date.distantPast),
                    onValueChange: { newValue in
                        MusicManager.shared.setVolume(to: newValue)
                    },
                    onDragChange: { newValue in
                        let now = Date()
                        if now.timeIntervalSince(lastVolumeUpdateTime) > volumeUpdateThrottle {
                            MusicManager.shared.setVolume(to: newValue)
                            lastVolumeUpdateTime = now
                        }
                    }
                )
                .frame(width: 48, height: 8)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .clipped()
        .onReceive(musicManager.$volume) { volume in
            if !dragging {
                volumeSliderValue = volume
            }
        }
        .onReceive(musicManager.$volumeControlSupported) { supported in
            if !supported {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showVolumeSlider = false
                }
            }
        }
        .onChange(of: showVolumeSlider) { _, isShowing in
            if isShowing {
                // Sync volume from app when slider appears
                Task {
                    await MusicManager.shared.syncVolumeFromActiveApp()
                }
            }
        }
        .onDisappear {
            // volumeUpdateTask?.cancel() // No longer needed
        }
    }
    
    
    private var volumeIcon: String {
        if !musicManager.volumeControlSupported {
            return "speaker.slash"
        } else if volumeSliderValue == 0 {
            return "speaker.slash.fill"
        } else if volumeSliderValue < 0.33 {
            return "speaker.1.fill"
        } else if volumeSliderValue < 0.66 {
            return "speaker.2.fill"
        } else {
            return "speaker.3.fill"
        }
    }
}

// MARK: - Main View

struct NotchHomeView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var webcamManager = WebcamManager.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    let albumArtNamespace: Namespace.ID

    var body: some View {
        Group {
            if !coordinator.firstLaunch {
                mainContent
            }
        }
        // simplified: use a straightforward opacity transition
        .transition(.opacity)
    }

    private var shouldShowCamera: Bool {
        Defaults[.showMirror] && webcamManager.cameraAvailable && vm.isCameraExpanded
    }

    private var mainContent: some View {
        HStack(alignment: .top, spacing: (shouldShowCamera && Defaults[.showCalendar]) ? 10 : 15) {
            MusicPlayerView(albumArtNamespace: albumArtNamespace)

            if Defaults[.showCalendar] {
                CalendarView()
                    .frame(width: shouldShowCamera ? 170 : 215)
                    .onHover { isHovering in
                        vm.isHoveringCalendar = isHovering
                    }
                    .environmentObject(vm)
                    .transition(.opacity)
            }

            if shouldShowCamera {
                CameraPreviewView(webcamManager: webcamManager)
                    .scaledToFit()
                    .opacity(vm.notchState == .closed ? 0 : 1)
                    .blur(radius: vm.notchState == .closed ? 20 : 0)
                    .animation(.interactiveSpring(response: 0.32, dampingFraction: 0.76, blendDuration: 0), value: shouldShowCamera)
            }
        }
        .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .top)), removal: .opacity))
        .blur(radius: vm.notchState == .closed ? 30 : 0)
    }
}

struct MusicSliderView: View {
    @Binding var sliderValue: Double
    @Binding var duration: Double
    @Binding var lastDragged: Date
    var color: NSColor
    @Binding var dragging: Bool
    let currentDate: Date
    let timestampDate: Date
    let elapsedTime: Double
    let playbackRate: Double
    let isPlaying: Bool
    var onValueChange: (Double) -> Void


    var body: some View {
        VStack {
            CustomSlider(
                value: $sliderValue,
                range: 0...duration,
                color: Defaults[.sliderColor] == SliderColorEnum.albumArt
                    ? Color(nsColor: color).ensureMinimumBrightness(factor: 0.8)
                    : Defaults[.sliderColor] == SliderColorEnum.accent ? .effectiveAccent : .white,
                dragging: $dragging,
                lastDragged: $lastDragged,
                onValueChange: onValueChange
            )
            .frame(height: 10, alignment: .center)

            HStack {
                Text(timeString(from: sliderValue))
                Spacer()
                Text(timeString(from: duration))
            }
            .fontWeight(.medium)
            .foregroundColor(
                Defaults[.playerColorTinting]
                    ? Color(nsColor: color).ensureMinimumBrightness(factor: 0.6) : .gray
            )
            .font(.caption)
        }
        .onChange(of: currentDate) {
           guard !dragging, timestampDate.timeIntervalSince(lastDragged) > -1 else { return }
            sliderValue = MusicManager.shared.estimatedPlaybackPosition(at: currentDate)
        }
    }

    func timeString(from seconds: Double) -> String {
        let totalMinutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainingSeconds)
        } else {
            return String(format: "%d:%02d", minutes, remainingSeconds)
        }
    }
}

struct CustomSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var color: Color = .white
    @Binding var dragging: Bool
    @Binding var lastDragged: Date
    var onValueChange: ((Double) -> Void)?
    var onDragChange: ((Double) -> Void)?

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = CGFloat(dragging ? 9 : 5)
            let rangeSpan = range.upperBound - range.lowerBound

            let progress = rangeSpan == .zero ? 0 : (value - range.lowerBound) / rangeSpan
            let filledTrackWidth = min(max(progress, 0), 1) * width

            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(.gray.opacity(0.3))
                    .frame(height: height)

                Rectangle()
                    .fill(color)
                    .frame(width: filledTrackWidth, height: height)
            }
            .cornerRadius(height / 2)
            .frame(height: 10)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        withAnimation {
                            dragging = true
                        }
                        let newValue = range.lowerBound + Double(gesture.location.x / width) * rangeSpan
                        value = min(max(newValue, range.lowerBound), range.upperBound)
                        onDragChange?(value)
                    }
                    .onEnded { _ in
                        onValueChange?(value)
                        dragging = false
                        lastDragged = Date()
                    }
            )
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: dragging)
        }
    }
}

// MARK: - Dynamic Island home

// The same black surface is retained across compact and expanded states, so
// its size and corner radius can interpolate rather than swapping rectangles.
private struct IslandLayerEffect: ViewModifier {
    let hidden: Bool
    func body(content: Content) -> some View {
        content.opacity(hidden ? 0 : 1)
            .blur(radius: hidden ? 8 : 0)
            .scaleEffect(hidden ? 0.86 : 1)
    }
}

private let islandContentTransition = AnyTransition.modifier(
    active: IslandLayerEffect(hidden: true), identity: IslandLayerEffect(hidden: false)
)

private struct IslandPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.90 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

/// The invisible hover target should be a narrow strip, not a large rectangle
/// covering applications underneath the notch window.
private struct IslandHitShape: Shape {
    let width: CGFloat
    let height: CGFloat
    let top: CGFloat
    let cornerRadius: CGFloat
    let visible: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(CGRect(x: rect.midX - min(380, rect.width) / 2,
                            y: rect.minY, width: min(380, rect.width), height: 14))
        if visible {
            let island = CGRect(x: rect.midX - width / 2, y: rect.minY + top,
                                width: width, height: height)
            path.addRoundedRect(in: island, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        }
        return path
    }
}

struct DynamicIslandSurface: View {
    @EnvironmentObject private var vm: BoringViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var music = MusicManager.shared
    @ObservedObject private var battery = BatteryStatusViewModel.shared
    @Default(.showNotHumanFace) private var showFace
    @Default(.showPowerStatusNotifications) private var showPowerNotifications
    let isHovering: Bool

    private enum CompactMode { case idle, music, battery, hud, download, face }

    private var mode: CompactMode {
        if coordinator.sneakPeek.show && coordinator.sneakPeek.type != .music && coordinator.sneakPeek.type != .battery {
            return .hud
        }
        if coordinator.expandingView.show && coordinator.expandingView.type == .battery && showPowerNotifications {
            return .battery
        }
        if coordinator.expandingView.show && coordinator.expandingView.type == .download { return .download }
        if music.isPlaying && coordinator.musicLiveActivityEnabled && !vm.hideOnClosed { return .music }
        if showFace && !vm.hideOnClosed { return .face }
        return .idle
    }

    private var topInset: CGFloat { dynamicIslandTopInset(screenUUID: vm.screenUUID) }
    private var openScale: CGFloat { dynamicIslandExpandedScale(screenUUID: vm.screenUUID) }
    private var expanded: Bool { vm.notchState == .open }
    private var isVisible: Bool { expanded || isHovering || mode != .idle }
    private var islandHeight: CGFloat { expanded ? 186 * openScale : 37 }
    private var islandWidth: CGFloat {
        if expanded { return 396 * openScale }
        switch mode {
        case .idle: return 126
        case .music, .battery, .download: return 226
        case .hud: return 250
        case .face: return 160
        }
    }
    private var cornerRadius: CGFloat { expanded ? 46 * openScale : 18.5 }
    private var spring: Animation { reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.62, dampingFraction: 0.78) }

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear.frame(width: 380, height: 14)
            island
                .padding(.top, topInset)
                .opacity(isVisible ? 1 : 0)
                .offset(y: isVisible || reduceMotion ? 0 : -(topInset + islandHeight + 24))
                .scaleEffect(isVisible || reduceMotion ? 1 : 0.8, anchor: .top)
                .allowsHitTesting(isVisible)
        }
        .frame(width: max(380, islandWidth), height: topInset + islandHeight, alignment: .top)
        .contentShape(IslandHitShape(width: islandWidth, height: islandHeight, top: topInset, cornerRadius: cornerRadius, visible: isVisible))
        .animation(spring, value: vm.notchState)
        .animation(spring, value: mode)
        .animation(isVisible ? spring : .easeIn(duration: 0.28), value: isVisible)
        .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data], isTargeted: $vm.dragDetectorTargeting) { providers in
            guard Defaults[.boringShelf], vm.notchState == .closed else { return false }
            vm.dropEvent = true
            ShelfStateViewModel.shared.load(providers)
            return true
        }
    }

    private var island: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.black)
            .frame(width: islandWidth, height: islandHeight)
            .overlay {
                ZStack {
                    if expanded {
                        Group {
                            if coordinator.currentView == .shelf {
                                DynamicIslandShelfView()
                            } else {
                                DynamicIslandHomeView()
                            }
                        }
                        .scaleEffect(openScale)
                        .frame(width: 396 * openScale, height: 186 * openScale)
                        .transition(islandContentTransition)
                    } else {
                        compactContent
                            .id(mode)
                            .transition(islandContentTransition)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(.white.opacity(expanded ? 0.10 : 0.07), lineWidth: 0.5))
            .shadow(color: .black.opacity(expanded ? 0.55 : 0.28), radius: expanded ? 20 : 9, y: expanded ? 12 : 6)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .onTapGesture {
                if !expanded {
                    withAnimation(spring) { vm.open() }
                }
            }
    }

    @ViewBuilder
    private var compactContent: some View {
        switch mode {
        case .music:
            HStack {
                Image(nsImage: music.albumArt).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: 25, height: 25).clipShape(RoundedRectangle(cornerRadius: 7))
                Spacer()
                IslandPlayingDots(isPlaying: music.isPlaying, color: Color(nsColor: music.avgColor))
            }.padding(.leading, 6).padding(.trailing, 15)
        case .battery:
            HStack {
                Image(systemName: battery.isCharging ? "battery.100.bolt" : "battery.100")
                Spacer()
                Text(battery.statusText.isEmpty ? "Power" : battery.statusText).lineLimit(1)
                if battery.maxCapacity > 0 {
                    Text("\(Int(max(0, min(100, battery.levelBattery / battery.maxCapacity * 100))))%")
                }
            }.foregroundStyle(battery.isPluggedIn ? .green : .white).padding(.horizontal, 15)
        case .hud:
            HStack(spacing: 10) {
                Image(systemName: hudIcon).frame(width: 20)
                if coordinator.sneakPeek.type == .mic {
                    Text(coordinator.sneakPeek.value == 0 ? "Muted" : "Unmuted")
                    Spacer()
                } else {
                    DraggableProgressBar(value: $coordinator.sneakPeek.value) { value in
                        if coordinator.sneakPeek.type == .volume {
                            VolumeManager.shared.setAbsolute(Float32(value))
                        } else if coordinator.sneakPeek.type == .brightness {
                            BrightnessManager.shared.setAbsolute(value: Float32(value))
                        }
                    }
                    if Defaults[.showClosedNotchHUDPercentage] {
                        Text("\(Int(coordinator.sneakPeek.value * 100))%")
                            .font(.caption).foregroundStyle(.gray)
                    }
                }
            }.padding(.horizontal, 15)
        case .download:
            HStack { Image(systemName: "arrow.down.circle.fill"); Spacer(); Text("Download") }
                .padding(.horizontal, 15)
        case .face:
            MinimalFaceFeatures().frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 16)
        case .idle:
            Color.clear
        }
    }

    private var hudIcon: String {
        switch coordinator.sneakPeek.type {
        case .volume:
            return coordinator.sneakPeek.icon.isEmpty ? "speaker.wave.2.fill" : coordinator.sneakPeek.icon
        case .brightness: return "sun.max.fill"
        case .backlight: return "light.max"
        case .mic: return coordinator.sneakPeek.value == 0 ? "mic.slash.fill" : "mic.fill"
        default: return "circle.fill"
        }
    }
}

/// A small dotted, gently moving indicator rather than a bar waveform.
private struct IslandPlayingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPlaying: Bool
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: !isPlaying || reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2.5) {
                ForEach(0..<5, id: \.self) { index in
                    let wave = isPlaying && !reduceMotion ? sin(time * 5 - Double(index) * 0.8) : 0
                    Circle().fill(color.ensureMinimumBrightness(factor: 0.6))
                        .frame(width: 3.5, height: 3.5)
                        .offset(y: CGFloat(wave) * 4)
                        .opacity(isPlaying ? 1 : 0.5)
                }
            }
            .frame(width: 27, height: 18)
            .accessibilityHidden(true)
        }
    }
}

private struct DynamicIslandShelfView: View {
    @ObservedObject private var coordinator = BoringViewCoordinator.shared

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Button { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { coordinator.currentView = .home } } label: {
                    Image(systemName: "chevron.left").frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .accessibilityLabel("Back to home").help("Back to home")
                Text("Shelf").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button { SettingsWindowController.shared.showWindow() } label: {
                    Image(systemName: "gearshape").frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .accessibilityLabel("Settings").help("Settings")
            }
            .foregroundStyle(.white.opacity(0.8))
            .buttonStyle(IslandPressStyle())
            ShelfView(isIslandStyle: true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 18)
        .frame(width: 396, height: 186)
        .foregroundStyle(.white)
    }
}

struct DynamicIslandHomeView: View {
    @EnvironmentObject private var vm: BoringViewModel
    @ObservedObject private var music = MusicManager.shared
    @ObservedObject private var battery = BatteryStatusViewModel.shared
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @State private var page: Page = .music
    @State private var seekValue: Double = 0
    @State private var dragging = false
    @State private var lastDragged = Date.distantPast
    @State private var showClockSetup = false

    private enum Page { case music, home }
    private var hasMedia: Bool {
        // A paused track remains controllable after the compact activity goes idle.
        music.isPlaying || (!music.songTitle.isEmpty && music.songTitle != "I'm Handsome")
    }
    private let orange = Color(red: 1, green: 0.62, blue: 0.04)
    private var batteryPercent: Int {
        guard battery.maxCapacity > 0 else { return 0 }
        return Int(max(0, min(100, (battery.levelBattery / battery.maxCapacity * 100).rounded())))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if page == .music && hasMedia {
                    mediaPage.transition(islandContentTransition)
                } else {
                    homePage.transition(islandContentTransition)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 28)
            footer.padding(.bottom, 4)
        }
        .frame(width: 396, height: 186)
        .foregroundStyle(.white)
        .onAppear { page = hasMedia ? .music : .home }
        .onChange(of: hasMedia) { _, available in
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                if !available { page = .home }
                else { page = .music }
            }
        }
        .alert("Set up Clock timers", isPresented: $showClockSetup) {
            Button("Open Shortcuts") { NSWorkspace.shared.open(URL(string: "shortcuts://")!) }
            Button("OK", role: .cancel) { }
        } message: {
            Text("Create a shortcut named Island Timer that receives text input and uses it as minutes in Clock's Start Timer action. Then try again. You can manage the timer in Clock.")
        }
    }

    private var mediaPage: some View {
        VStack(spacing: 7) {
            HStack(spacing: 14) {
                Button { music.openMusicApp() } label: {
                    Image(nsImage: music.albumArt).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(IslandPressStyle()).help("Open media app")
                VStack(alignment: .leading, spacing: 2) {
                    Text(music.songTitle.isEmpty || music.songTitle == "I'm Handsome" ? "Now Playing" : music.songTitle)
                        .font(.system(size: 17, weight: .semibold)).lineLimit(1)
                    Text(music.artistName.isEmpty ? music.album : music.artistName)
                        .font(.system(size: 14)).foregroundStyle(.gray).lineLimit(1)
                }
                Spacer(minLength: 2)
                IslandPlayingDots(isPlaying: music.isPlaying, color: Color(nsColor: music.avgColor))
            }
            TimelineView(.animation(minimumInterval: 0.25)) { context in
                let position = dragging ? seekValue : music.estimatedPlaybackPosition(at: context.date)
                VStack(spacing: 4) {
                    CustomSlider(value: $seekValue, range: 0...max(0, music.songDuration), color: .white,
                                 dragging: $dragging, lastDragged: $lastDragged,
                                 onValueChange: { music.seek(to: $0) })
                        .frame(height: 8)
                        .disabled(music.songDuration <= 0)
                    HStack {
                        Text(formatTime(position))
                        Spacer()
                        Text("-" + formatTime(max(0, music.songDuration - position)))
                    }.font(.system(size: 11, weight: .medium)).foregroundStyle(.gray)
                }
                .onChange(of: context.date) { _, date in
                    if !dragging && date.timeIntervalSince(lastDragged) > 1 {
                        seekValue = music.estimatedPlaybackPosition(at: date)
                    }
                }
            }
            HStack(spacing: 58) {
                mediaButton("backward.fill", label: "Previous", size: 21) { music.previousTrack() }
                mediaButton(music.isPlaying ? "pause.fill" : "play.fill", label: music.isPlaying ? "Pause" : "Play", size: 27) { music.togglePlay() }
                mediaButton("forward.fill", label: "Next", size: 21) { music.nextTrack() }
            }
            .frame(maxWidth: .infinity)
        }.frame(maxHeight: .infinity, alignment: .top)
    }

    private var homePage: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 34, weight: .bold)).monospacedDigit()
                        .minimumScaleFactor(0.75).lineLimit(1)
                    Text(context.date, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                        .font(.system(size: 14)).foregroundStyle(.gray).lineLimit(1)
                }
                Spacer()
                if battery.maxCapacity > 0 {
                    HStack(spacing: 7) {
                        Text("\(batteryPercent)%")
                        Image(systemName: battery.isCharging ? "battery.100.bolt" : "battery.100")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(.white.opacity(0.1), in: Capsule())
                    .accessibilityLabel("Battery \(batteryPercent) percent\(battery.isCharging ? ", charging" : "")")
                }
            }
            Spacer(minLength: 7)
            Text("START CLOCK TIMER").font(.system(size: 10, weight: .semibold)).tracking(1.2).foregroundStyle(.gray)
            HStack(spacing: 10) {
                ForEach([1, 5, 10, 30], id: \.self) { minutes in
                    Button { startClockTimer(minutes: minutes) } label: {
                        (Text("\(minutes)").font(.system(size: 17, weight: .semibold)) + Text(" min").font(.system(size: 12, weight: .semibold)))
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background(orange.opacity(0.17), in: Capsule())
                    }.buttonStyle(IslandPressStyle()).foregroundStyle(orange)
                    .accessibilityLabel("Start \(minutes) minute Clock timer")
                }
            }.padding(.top, 7)
        }.frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func startClockTimer(minutes: Int) {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [
            URLQueryItem(name: "name", value: "Island Timer"),
            URLQueryItem(name: "input", value: "text"),
            URLQueryItem(name: "text", value: String(minutes))
        ]
        guard let url = components.url, NSWorkspace.shared.open(url) else {
            showClockSetup = true
            return
        }
    }

    private func openClock() {
        let clock = URL(fileURLWithPath: "/System/Applications/Clock.app")
        NSWorkspace.shared.openApplication(at: clock, configuration: NSWorkspace.OpenConfiguration())
    }

    private var footer: some View {
        HStack {
            if Defaults[.boringShelf] {
                Button { coordinator.currentView = .shelf } label: {
                    Image(systemName: "tray").frame(width: 24, height: 24).contentShape(Rectangle())
                }
                    .help("Open Shelf")
            }
            Spacer()
            if hasMedia {
                pageButton(.music, label: "Now playing")
                pageButton(.home, label: "Clock and timer")
            }
            Spacer()
            Button { openClock() } label: {
                Image(systemName: "clock").frame(width: 24, height: 24).contentShape(Rectangle())
            }
                .help("Open Clock to view or manage timers")
                .accessibilityLabel("Open Clock")
            Button { showClockSetup = true } label: {
                Image(systemName: "questionmark.circle").frame(width: 24, height: 24).contentShape(Rectangle())
            }
                .help("Clock timer setup")
            Button { SettingsWindowController.shared.showWindow() } label: {
                Image(systemName: "gearshape").frame(width: 24, height: 24).contentShape(Rectangle())
            }
                .help("Settings")
        }
        .font(.system(size: 10)).foregroundStyle(.gray)
        .buttonStyle(IslandPressStyle()).padding(.horizontal, 27)
    }

    private func pageButton(_ target: Page, label: String) -> some View {
        Button { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { page = target } } label: {
            Circle().fill(page == target ? .white : .gray.opacity(0.6)).frame(width: 6, height: 6)
                .frame(width: 14, height: 14).contentShape(Rectangle())
        }.accessibilityLabel(label)
    }

    private func mediaButton(_ icon: String, label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).font(.system(size: size, weight: .semibold)).frame(width: 32, height: 32) }
            .buttonStyle(IslandPressStyle()).accessibilityLabel(label).help(label)
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let value = seconds.isFinite ? max(0, Int(seconds)) : 0
        if value >= 3600 { return String(format: "%d:%02d:%02d", value / 3600, (value / 60) % 60, value % 60) }
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
