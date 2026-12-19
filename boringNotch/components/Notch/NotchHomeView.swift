//
//  NotchHomeView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-18.
//  Modified by Harsh Vardhan Goswami & Richard Kunkli & Mustafa Ramadan
//

import AVFoundation
import Combine
import Defaults
import EventKit
import SwiftUI
import UserNotifications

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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        withAnimation {
                            dragging = true
                        }
                        guard width > 0 else { return }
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
    let hoverHeight: CGFloat
    let visible: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(CGRect(x: rect.midX - min(380, rect.width) / 2,
                            y: rect.minY, width: min(380, rect.width), height: hoverHeight))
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
    @ObservedObject private var timer = IslandTimer.shared
    @Default(.showNotHumanFace) private var showFace
    @Default(.showPowerStatusNotifications) private var showPowerNotifications
    @Default(.enableShadow) private var enableShadow
    @Default(.cornerRadiusScaling) private var cornerRadiusScaling
    @Default(.extendHoverArea) private var extendHoverArea
    @Default(.coloredSpectrogram) private var coloredSpectrogram
    @Default(.inlineHUD) private var inlineHUD
    @Default(.sneakPeekStyles) private var sneakPeekStyle
    let isHovering: Bool

    private enum CompactMode { case idle, music, timer, battery, hud, download, face }

    private var mode: CompactMode {
        if coordinator.sneakPeek.show && coordinator.sneakPeek.type != .music && coordinator.sneakPeek.type != .battery {
            return .hud
        }
        if coordinator.expandingView.show && coordinator.expandingView.type == .battery && showPowerNotifications {
            return .battery
        }
        if coordinator.expandingView.show && coordinator.expandingView.type == .download { return .download }
        // An active timer remains visible even when media is playing.
        if timer.hasTimer && !vm.hideOnClosed { return .timer }
        let musicPeek = (coordinator.sneakPeek.show && coordinator.sneakPeek.type == .music)
            || (coordinator.expandingView.show && coordinator.expandingView.type == .music)
        if !vm.hideOnClosed && ((coordinator.musicLiveActivityEnabled && (music.isPlaying || !music.isPlayerIdle)) || musicPeek) { return .music }
        if showFace && !vm.hideOnClosed { return .face }
        return .idle
    }

    private var topInset: CGFloat { dynamicIslandTopInset(screenUUID: vm.screenUUID) }
    private var openScale: CGFloat { dynamicIslandExpandedScale(screenUUID: vm.screenUUID) }
    private var expanded: Bool { vm.notchState == .open }
    private var isVisible: Bool {
        if expanded || isHovering { return true }
        // Media alone behaves like the idle pill; alerts and timers remain visible.
        switch mode {
        case .idle, .music: return false
        case .timer, .battery, .hud, .download, .face: return true
        }
    }
    private var islandHeight: CGFloat { expanded ? 186 * openScale : 37 }
    private var islandWidth: CGFloat {
        if expanded { return 396 * openScale }
        switch mode {
        case .idle: return 126
        case .music: return !coordinator.musicLiveActivityEnabled && sneakPeekStyle == .inline ? 250 : 320
        case .battery, .download: return 226
        case .timer: return 190
        case .hud: return inlineHUD ? 220 : 250
        case .face: return 160
        }
    }
    private var cornerRadius: CGFloat { expanded ? (cornerRadiusScaling ? 46 : 28) * openScale : 18.5 }
    private var hoverHeight: CGFloat { extendHoverArea ? 25 : 14 }
    private var spring: Animation { reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.48, dampingFraction: 0.84) }

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear.frame(width: 380, height: hoverHeight)
            island
                .padding(.top, topInset)
                .opacity(isVisible ? 1 : 0)
                .offset(y: isVisible || reduceMotion ? 0 : -(topInset + islandHeight + 24))
                .scaleEffect(isVisible || reduceMotion ? 1 : 0.8, anchor: .top)
                .allowsHitTesting(isVisible)
        }
        .frame(width: max(380, islandWidth), height: topInset + islandHeight, alignment: .top)
        .contentShape(IslandHitShape(width: islandWidth, height: islandHeight, top: topInset, cornerRadius: cornerRadius, hoverHeight: hoverHeight, visible: isVisible))
        .animation(spring, value: vm.notchState)
        .animation(spring, value: mode)
        .animation(isVisible ? spring : .easeIn(duration: 0.18), value: isVisible)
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
                        DynamicIslandHomeView()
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
            .shadow(color: enableShadow ? .black.opacity(expanded ? 0.55 : 0.28) : .clear, radius: expanded ? 20 : 9, y: expanded ? 12 : 6)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .simultaneousGesture(TapGesture().onEnded {
                if !expanded {
                    withAnimation(spring) { vm.open() }
                }
            })
    }

    @ViewBuilder
    private var compactContent: some View {
        switch mode {
        case .music:
            HStack(spacing: 8) {
                Image(nsImage: music.albumArt).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: 27, height: 27).clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
                IslandMarqueeTitle(text: music.songTitle.isEmpty || music.songTitle == "I'm Handsome" ? "Now Playing" : music.songTitle, isVisible: isVisible)
                    .frame(maxWidth: .infinity)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(compactRemaining(at: context.date))
                        .font(.system(size: 11, weight: .medium)).monospacedDigit()
                        .foregroundStyle(.white.opacity(0.55)).fixedSize()
                        .accessibilityLabel("Time remaining \(compactRemaining(at: context.date))")
                }
                IslandEqualizer(isPlaying: music.isPlaying && isVisible, color: coloredSpectrogram ? Color(nsColor: music.avgColor).ensureMinimumBrightness(factor: 0.6) : .white)
            }.padding(.leading, 6).padding(.trailing, 12)
        case .timer:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack {
                    Image(systemName: "timer")
                    Spacer()
                    Text(timer.formattedRemaining(at: context.date))
                        .monospacedDigit().fontWeight(.semibold)
                    if timer.isPaused { Image(systemName: "pause.fill").font(.caption2) }
                }
                .foregroundStyle(Color(red: 1, green: 0.62, blue: 0.04))
                .padding(.horizontal, 15)
            }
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

    private func compactRemaining(at date: Date) -> String {
        guard music.songDuration.isFinite, music.songDuration > 0 else { return "--:--" }
        let position = music.estimatedPlaybackPosition(at: date)
        guard position.isFinite else { return "--:--" }
        let seconds = Int(min(359_999, max(0, ceil(music.songDuration - position))))
        if seconds >= 3600 {
            return String(format: "-%d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
        }
        return String(format: "-%d:%02d", seconds / 60, seconds % 60)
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

// A measured, looping marquee: short titles stay still, long titles scroll.
private struct IslandTitleWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct IslandMarqueeTitle: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String
    let isVisible: Bool
    @State private var textWidth: CGFloat = 0
    @State private var started = Date()
    private let gap: CGFloat = 24

    var body: some View {
        GeometryReader { geometry in
            let scrolling = textWidth > geometry.size.width && !reduceMotion && isVisible
            TimelineView(.animation(minimumInterval: 0.05, paused: !scrolling)) { context in
                // Pause at the start so the title is readable before it scrolls.
                let elapsed = max(0, context.date.timeIntervalSince(started) - 1.5)
                let cycle = max(1, textWidth + gap)
                let offset = scrolling ? CGFloat(elapsed * 24).truncatingRemainder(dividingBy: cycle) : 0
                HStack(spacing: gap) {
                    title
                        .background(GeometryReader { measured in
                            Color.clear.preference(key: IslandTitleWidthKey.self, value: measured.size.width)
                        })
                    if scrolling { title.accessibilityHidden(true) }
                }
                .fixedSize(horizontal: true, vertical: false)
                .offset(x: -offset)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
                .clipped()
            }
        }
        .frame(height: 20)
        .onPreferenceChange(IslandTitleWidthKey.self) { textWidth = $0 }
        .onAppear { started = Date() }
        .onChange(of: text) { _, _ in started = Date() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private var title: some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
    }
}

/// Rounded equalizer bars, styled like the original compact player. The motion
/// is decorative, not an analysis of the audio stream.
private struct IslandEqualizer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPlaying: Bool
    var color: Color = .white
    private let heights: [CGFloat] = [7, 13, 20, 13, 7]

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.08, paused: !isPlaying || reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<5, id: \.self) { index in
                    let variation = isPlaying && !reduceMotion
                        ? 0.55 + 0.45 * (sin(time * 5.2 + Double(index) * 1.25) + 1) / 2
                        : 1.0
                    Capsule().fill(color.opacity(isPlaying ? 0.7 : 0.25))
                        .frame(width: 3.5, height: max(3.5, heights[index] * CGFloat(variation)))
                }
            }
            .frame(width: 28, height: 20)
            .accessibilityHidden(true)
        }
    }
}

// Ringtones stay in the app container, so access survives a restart without
// holding access to the original file selected by the user.
@MainActor
final class IslandRingtoneLibrary: ObservableObject {
    static let shared = IslandRingtoneLibrary()
    private let storageKey = "islandTimerCustomRingtones"
    @Published private(set) var items: [ImportedIslandRingtone] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let stored = try? JSONDecoder().decode([ImportedIslandRingtone].self, from: data) {
            items = stored
        }
    }

    static var audioDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BoringNotch/Ringtones", isDirectory: true)
    }
    static var soundsDirectory: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sounds", isDirectory: true)
    }
    static func selection(for item: ImportedIslandRingtone) -> String { "custom:" + item.id.uuidString }

    func item(for selection: String) -> ImportedIslandRingtone? {
        items.first { Self.selection(for: $0) == selection }
    }

    func importFile(_ source: URL) async throws -> String {
        let audioDirectory = Self.audioDirectory
        let soundsDirectory = Self.soundsDirectory
        let item = try await Task.detached(priority: .userInitiated) {
            try IslandRingtoneImporter.importFile(source, audioDirectory: audioDirectory, soundsDirectory: soundsDirectory)
        }.value
        items.append(item)
        save()
        return Self.selection(for: item)
    }

    func remove(_ item: ImportedIslandRingtone) {
        let selection = Self.selection(for: item)
        if Defaults[.islandTimerRingtone] == selection {
            Defaults[.islandTimerRingtone] = "Glass"
            IslandTimer.shared.ringtoneChanged()
        }
        items.removeAll { $0.id == item.id }
        save()
        if item.audioFilename == URL(fileURLWithPath: item.audioFilename).lastPathComponent {
            try? FileManager.default.removeItem(at: Self.audioDirectory.appendingPathComponent(item.audioFilename))
        }
        if item.notificationFilename == URL(fileURLWithPath: item.notificationFilename).lastPathComponent {
            try? FileManager.default.removeItem(at: Self.soundsDirectory.appendingPathComponent(item.notificationFilename))
        }
    }

    func audioURL(for selection: String) -> URL? {
        if let item = item(for: selection), item.audioFilename == URL(fileURLWithPath: item.audioFilename).lastPathComponent {
            return Self.audioDirectory.appendingPathComponent(item.audioFilename)
        }
        let name = IslandTimer.ringtones.contains(selection) ? selection : "Glass"
        return URL(fileURLWithPath: "/System/Library/Sounds").appendingPathComponent(name + ".aiff")
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: storageKey) }
    }
}

@MainActor
final class IslandSoundPlayer: ObservableObject {
    private var player: AVAudioPlayer?

    func play(selection: String, volume: Double, plays: Int) {
        stop()
        guard let url = IslandRingtoneLibrary.shared.audioURL(for: selection),
              let newPlayer = try? AVAudioPlayer(contentsOf: url) else {
            NSSound.beep()
            return
        }
        newPlayer.volume = Float(max(0, min(1, volume)))
        newPlayer.numberOfLoops = max(1, min(10, plays)) - 1
        player = newPlayer
        newPlayer.play()
    }

    func setVolume(_ value: Double) { player?.volume = Float(max(0, min(1, value))) }
    func stop() { player?.stop(); player = nil }
}

// This timer belongs to the island; it does not read or modify Apple Clock.
@MainActor
final class IslandTimer: ObservableObject {
    static let shared = IslandTimer()
    static let notificationPrefix = "dynamic-island-timer."
    static let ringtones = ["Glass", "Ping", "Hero", "Basso", "Pop", "Submarine", "Tink"]
    private let defaults = UserDefaults.standard
    private var localAlarm: Timer?
    private let soundPlayer = IslandSoundPlayer()
    private var requestID: String?
    @Published private(set) var endDate: Date?
    @Published private(set) var pausedRemaining: TimeInterval = 0
    @Published private(set) var totalDuration: TimeInterval = 0
    @Published private(set) var hasTimer = false
    @Published var errorMessage: String?

    var isPaused: Bool { hasTimer && endDate == nil }

    private init() {
        hasTimer = defaults.bool(forKey: "islandTimerActive")
        endDate = defaults.object(forKey: "islandTimerEnd") as? Date
        pausedRemaining = defaults.double(forKey: "islandTimerPausedRemaining")
        totalDuration = defaults.double(forKey: "islandTimerTotalDuration")
        requestID = defaults.string(forKey: "islandTimerNotificationID")
        if totalDuration <= 0 { totalDuration = max(remaining(), 1) }
        if hasTimer && endDate == nil && pausedRemaining <= 0 { hasTimer = false }
        armLocalAlarm()
    }

    func remaining(at date: Date = Date()) -> TimeInterval {
        max(0, endDate.map { $0.timeIntervalSince(date) } ?? pausedRemaining)
    }

    func formattedRemaining(at date: Date) -> String {
        let seconds = Int(min(359_999, ceil(remaining(at: date))))
        return seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    func start(minutes: Int) { start(seconds: TimeInterval(minutes * 60)) }

    func start(seconds: TimeInterval) {
        guard seconds.isFinite, seconds >= 1, seconds <= 86_399 else { return }
        cancelNotification()
        totalDuration = seconds
        pausedRemaining = 0
        endDate = Date().addingTimeInterval(seconds)
        hasTimer = true
        errorMessage = nil
        save()
        armLocalAlarm()
        scheduleNotification()
    }

    func pause() {
        guard hasTimer, endDate != nil else { return }
        let timeLeft = remaining()
        guard timeLeft > 0 else { return }
        cancelNotification()
        localAlarm?.invalidate()
        localAlarm = nil
        pausedRemaining = timeLeft
        endDate = nil
        save()
    }

    func resume() {
        guard isPaused, pausedRemaining > 0 else { return }
        endDate = Date().addingTimeInterval(pausedRemaining)
        pausedRemaining = 0
        save()
        armLocalAlarm()
        scheduleNotification()
    }

    func cancel() {
        cancelNotification()
        localAlarm?.invalidate()
        localAlarm = nil
        soundPlayer.stop()
        hasTimer = false
        endDate = nil
        pausedRemaining = 0
        totalDuration = 0
        save()
    }

    func ringtoneChanged() {
        guard hasTimer, endDate != nil, remaining() > 0 else { return }
        cancelNotification()
        scheduleNotification()
    }

    private func armLocalAlarm() {
        localAlarm?.invalidate()
        guard hasTimer, let endDate, endDate > Date() else { return }
        let alarm = Timer(fire: endDate, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.playRingtone() }
        }
        localAlarm = alarm
        RunLoop.main.add(alarm, forMode: .common)
    }

    func playRingtone() {
        soundPlayer.play(selection: Defaults[.islandTimerRingtone],
                         volume: Defaults[.islandTimerVolume], plays: Defaults[.islandTimerPlays])
    }

    func volumeChanged() { soundPlayer.setVolume(Defaults[.islandTimerVolume]) }

    private func cancelNotification() {
        if let requestID {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [requestID])
        }
        // Also remove the fixed identifier used by the previous build.
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["dynamic-island-timer"])
        requestID = nil
        defaults.removeObject(forKey: "islandTimerNotificationID")
    }

    private func scheduleNotification() {
        let id = Self.notificationPrefix + UUID().uuidString
        requestID = id
        defaults.set(id, forKey: "islandTimerNotificationID")
        Task { @MainActor in
            do {
                let center = UNUserNotificationCenter.current()
                let allowed = try await center.requestAuthorization(options: [.alert, .sound])
                guard requestID == id, hasTimer, endDate != nil else { return }
                guard allowed else {
                    errorMessage = "Your timer is running, but notifications are off. Keep Boring Notch open to hear it, or enable notifications in System Settings."
                    return
                }
                let seconds = remaining()
                guard seconds > 0 else { return }
                let content = UNMutableNotificationContent()
                content.title = "Island timer"
                content.body = "Time is up."
                content.sound = notificationSound()
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
                try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                // A pause or cancel may have happened while add was in flight.
                if requestID != id { center.removePendingNotificationRequests(withIdentifiers: [id]) }
            } catch {
                guard requestID == id else { return }
                errorMessage = "Your timer is running, but its notification could not be scheduled. Keep Boring Notch open to hear it. \(error.localizedDescription)"
            }
        }
    }

    private func notificationSound() -> UNNotificationSound {
        let selected = Defaults[.islandTimerRingtone]
        if let custom = IslandRingtoneLibrary.shared.item(for: selected),
           custom.notificationFilename == URL(fileURLWithPath: custom.notificationFilename).lastPathComponent,
           FileManager.default.fileExists(atPath: IslandRingtoneLibrary.soundsDirectory.appendingPathComponent(custom.notificationFilename).path) {
            return UNNotificationSound(named: UNNotificationSoundName(rawValue: custom.notificationFilename))
        }
        let name = Self.ringtones.contains(selected) ? selected : "Glass"
        let filename = name + ".aiff"
        let source = URL(fileURLWithPath: "/System/Library/Sounds").appendingPathComponent(filename)
        guard let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else { return .default }
        let folder = library.appendingPathComponent("Sounds", isDirectory: true)
        let destination = folder.appendingPathComponent("IslandTimer-" + filename)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.copyItem(at: source, to: destination)
            }
            return UNNotificationSound(named: UNNotificationSoundName(rawValue: destination.lastPathComponent))
        } catch {
            NSLog("Island timer: could not prepare notification sound: %@", error.localizedDescription)
            return .default
        }
    }

    private func save() {
        defaults.set(hasTimer, forKey: "islandTimerActive")
        defaults.set(endDate, forKey: "islandTimerEnd")
        defaults.set(pausedRemaining, forKey: "islandTimerPausedRemaining")
        defaults.set(totalDuration, forKey: "islandTimerTotalDuration")
    }
}

struct DynamicIslandHomeView: View {
    @EnvironmentObject private var vm: BoringViewModel
    @ObservedObject private var music = MusicManager.shared
    @ObservedObject private var battery = BatteryStatusViewModel.shared
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var timer = IslandTimer.shared
    @ObservedObject private var calendar = CalendarManager.shared
    @ObservedObject private var webcam = WebcamManager.shared
    @Default(.boringShelf) private var shelfEnabled
    @Default(.showCalendar) private var showCalendar
    @Default(.showMirror) private var showMirror
    @Default(.enableLyrics) private var enableLyrics
    @Default(.playerColorTinting) private var playerColorTinting
    @Default(.lightingEffect) private var lightingEffect
    @Default(.coloredSpectrogram) private var coloredSpectrogram
    @Default(.showOpenNotchHUD) private var showOpenHUD
    @AppStorage("islandLastPage") private var lastPage = "home"
    @Default(.musicControlSlots) private var islandSlots
    @Default(.sliderColor) private var sliderColor
    @Default(.showBatteryIndicator) private var showBatteryIndicator
    @Default(.showBatteryPercentage) private var showBatteryPercentage
    @Default(.showPowerStatusIcons) private var showPowerStatusIcons
    @Default(.settingsIconInNotch) private var showSettingsIcon
    @State private var page: Page = .music
    @State private var seekValue: Double = 0
    @State private var pendingSeek: PendingMediaSeek?
    @State private var dragging = false
    @State private var lastDragged = Date.distantPast
    @State private var editingCustomTimer = false
    @State private var customHours = 0
    @State private var customMinutes = 5
    @State private var customSeconds = 0
    private enum Page: String { case music, home, shelf, calendar, mirror, system }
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
                switch page {
                case .music:
                    if hasMedia { mediaPage.transition(islandContentTransition) }
                    else { emptyMediaPage.transition(islandContentTransition) }
                case .home:
                    homePage.transition(islandContentTransition)
                case .shelf:
                    shelfPage.transition(islandContentTransition)
                case .calendar:
                    calendarPage.transition(islandContentTransition)
                case .mirror:
                    mirrorPage.transition(islandContentTransition)
                case .system:
                    IslandSystemPage().transition(islandContentTransition)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 28)
            footer.padding(.bottom, 4)
            if showOpenHUD && coordinator.sneakPeek.show && isHUDType {
                OpenNotchHUD(type: $coordinator.sneakPeek.type, value: $coordinator.sneakPeek.value, icon: $coordinator.sneakPeek.icon)
                    .padding(.top, 8).padding(.trailing, 20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(.opacity)
            }
        }
        .frame(width: 396, height: 186)
        .foregroundStyle(.white)
        .onAppear {
            if coordinator.currentView == .shelf && shelfEnabled {
                page = .shelf
            } else if coordinator.openLastTabByDefault, let saved = Page(rawValue: lastPage), pageAvailable(saved) {
                page = saved
            } else {
                page = hasMedia ? .music : .home
            }
        }
        .onChange(of: coordinator.currentView) { _, view in
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                if view == .shelf && shelfEnabled { page = .shelf }
                else if page == .shelf { page = .home }
            }
        }
        .onChange(of: shelfEnabled) { _, enabled in
            if !enabled && page == .shelf { selectPage(.home) }
        }
        .onChange(of: showCalendar) { _, enabled in
            if !enabled && page == .calendar { selectPage(.home) }
        }
        .onChange(of: showMirror) { _, enabled in
            if !enabled && page == .mirror { selectPage(.home) }
        }
        .onChange(of: webcam.cameraAvailable) { _, available in
            if !available && page == .mirror { selectPage(.home) }
        }
        .alert("Island timer", isPresented: Binding(
            get: { timer.errorMessage != nil },
            set: { if !$0 { timer.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { timer.errorMessage = nil }
        } message: {
            Text(timer.errorMessage ?? "")
        }
    }

    private var isHUDType: Bool {
        switch coordinator.sneakPeek.type {
        case .volume, .brightness, .backlight, .mic: return true
        default: return false
        }
    }

    private func pageAvailable(_ target: Page) -> Bool {
        switch target {
        case .shelf: return shelfEnabled
        case .calendar: return showCalendar
        case .mirror: return showMirror && webcam.cameraAvailable
        default: return true
        }
    }

    private var calendarPage: some View {
        Group {
            if calendar.calendarAuthorizationStatus == .fullAccess || calendar.reminderAuthorizationStatus == .fullAccess {
                CalendarView()
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "calendar").font(.system(size: 22))
                    Text("Allow calendar or reminders access to see events.").font(.system(size: 12)).foregroundStyle(.gray)
                    Button("Set up access") {
                        Task {
                            await calendar.checkCalendarAuthorization()
                            await calendar.checkReminderAuthorization()
                        }
                    }.buttonStyle(.bordered)
                    Button("Open Settings") { SettingsWindowController.shared.showWindow() }
                        .font(.caption)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var mirrorPage: some View {
        HStack(spacing: 18) {
            CameraPreviewView(webcamManager: webcam).frame(width: 118, height: 118)
            VStack(alignment: .leading, spacing: 5) {
                Text("Mirror").font(.system(size: 16, weight: .semibold))
                Text("Click the preview to turn the camera on or off. After granting access, click again to start.")
                    .font(.system(size: 12)).foregroundStyle(.gray)
            }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyMediaPage: some View {
        VStack(spacing: 8) {
            Image(systemName: "music.note").font(.system(size: 23))
            Text("Nothing playing").font(.system(size: 15, weight: .semibold))
            Text("Play something to see it here").font(.system(size: 12)).foregroundStyle(.gray)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var shelfPage: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Shelf").font(.system(size: 15, weight: .semibold))
            ShelfView(isIslandStyle: true)
        }
    }

    private var mediaPage: some View {
        VStack(spacing: 7) {
            HStack(spacing: 14) {
                Button { music.openMusicApp() } label: {
                    Image(nsImage: music.albumArt).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 14))
                        .background {
                            if lightingEffect {
                                Image(nsImage: music.albumArt).resizable().aspectRatio(contentMode: .fill)
                                    .frame(width: 64, height: 64).blur(radius: 12).opacity(0.4)
                            }
                        }
                }.buttonStyle(IslandPressStyle()).help("Open media app")
                VStack(alignment: .leading, spacing: 2) {
                    Text(music.songTitle.isEmpty || music.songTitle == "I'm Handsome" ? "Now Playing" : music.songTitle)
                        .font(.system(size: 17, weight: .semibold)).lineLimit(1)
                    Text(music.artistName.isEmpty ? music.album : music.artistName)
                        .font(.system(size: 14))
                        .foregroundStyle(playerColorTinting ? Color(nsColor: music.avgColor).ensureMinimumBrightness(factor: 0.6) : .gray)
                        .lineLimit(1)
                    if enableLyrics {
                        TimelineView(.periodic(from: .now, by: 0.5)) { context in
                            Text(lyricText(at: context.date)).font(.system(size: 11))
                                .foregroundStyle(.gray).lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 2)
                IslandEqualizer(isPlaying: music.isPlaying, color: coloredSpectrogram ? Color(nsColor: music.avgColor).ensureMinimumBrightness(factor: 0.6) : .white)
            }
            TimelineView(.animation(minimumInterval: 0.25)) { context in
                let actualPosition = music.estimatedPlaybackPosition(at: context.date)
                let isWaiting = pendingSeek?.shouldWait(at: context.date, actualPosition: actualPosition, duration: music.songDuration) ?? false
                let pendingPosition = pendingSeek?.displayedPosition(at: context.date, duration: music.songDuration) ?? actualPosition
                let position = dragging ? seekValue : (isWaiting ? pendingPosition : actualPosition)
                VStack(spacing: 1) {
                    CustomSlider(value: $seekValue, range: 0...max(0, music.songDuration), color: islandSliderColor,
                                 dragging: $dragging, lastDragged: $lastDragged,
                                 onValueChange: { target in
                                     pendingSeek = PendingMediaSeek(position: target, started: Date(), wasPlaying: music.isPlaying, playbackRate: music.playbackRate)
                                     music.seek(to: target)
                                 })
                        .frame(height: 16)
                        .disabled(music.songDuration <= 0)
                        .help("Click or drag to seek")
                    HStack {
                        Text(formatTime(position))
                        Spacer()
                        if isWaiting { Text("Seeking…").accessibilityLabel("Waiting for playback position") }
                        Spacer()
                        Text("-" + formatTime(max(0, music.songDuration - position)))
                    }.font(.system(size: 11, weight: .medium)).foregroundStyle(.gray)
                }
                .onAppear { seekValue = actualPosition }
                .onChange(of: context.date) { _, date in
                    guard !dragging else { return }
                    let actual = music.estimatedPlaybackPosition(at: date)
                    if let pending = pendingSeek, pending.shouldWait(at: date, actualPosition: actual, duration: music.songDuration) {
                        seekValue = pending.displayedPosition(at: date, duration: music.songDuration)
                    } else {
                        pendingSeek = nil
                        seekValue = actual
                    }
                }
                .onChange(of: music.songTitle) { _, _ in pendingSeek = nil }
                .onChange(of: music.bundleIdentifier) { _, _ in pendingSeek = nil }
            }
            HStack(spacing: 0) {
                ForEach(0..<MusicControlButton.maxSlotCount, id: \.self) { index in
                    let slot = index < islandSlots.count ? islandSlots[index] : .none
                    islandControl(slot)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity)
        }.frame(maxHeight: .infinity, alignment: .top)
    }

    private func lyricText(at date: Date) -> String {
        if music.isFetchingLyrics { return "Loading lyrics…" }
        if !music.syncedLyrics.isEmpty { return music.lyricLine(at: music.estimatedPlaybackPosition(at: date)) }
        let text = music.currentLyrics.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "No lyrics found" : text.replacingOccurrences(of: "\n", with: " ")
    }

    private var islandSliderColor: Color {
        switch sliderColor {
        case .albumArt: return Color(nsColor: music.avgColor).ensureMinimumBrightness(factor: 0.8)
        case .accent: return .effectiveAccent
        default: return .white
        }
    }

    @ViewBuilder
    private func islandControl(_ slot: MusicControlButton) -> some View {
        switch slot {
        case .shuffle:
            mediaButton("shuffle", label: "Shuffle (if supported by the current media app)", size: 17, color: music.isShuffled ? .red : .white) { music.toggleShuffle() }
        case .previous:
            mediaButton("backward.fill", label: "Previous", size: 21) { music.previousTrack() }
        case .playPause:
            mediaButton(music.isPlaying ? "pause.fill" : "play.fill", label: music.isPlaying ? "Pause" : "Play", size: 27) { music.togglePlay() }
        case .next:
            mediaButton("forward.fill", label: "Next", size: 21) { music.nextTrack() }
        case .repeatMode:
            mediaButton(music.repeatMode == .one ? "repeat.1" : "repeat", label: "Repeat", size: 17,
                        color: music.repeatMode == .off ? .white : .red) { music.toggleRepeat() }
        case .volume:
            VolumeControlView().frame(minWidth: 76).help("Volume (supported apps only)")
        case .favorite:
            mediaButton(music.isFavoriteTrack ? "heart.fill" : "heart", label: "Favorite", size: 17,
                        color: music.isFavoriteTrack ? .red : .white) { music.toggleFavoriteTrack() }
                .disabled(!music.canFavoriteTrack).opacity(music.canFavoriteTrack ? 1 : 0.35)
        case .goBackward:
            mediaButton("gobackward.15", label: "Back 15 seconds", size: 17) { music.skip(seconds: -15) }
                .disabled(music.songDuration <= 0).opacity(music.songDuration > 0 ? 1 : 0.35)
        case .goForward:
            mediaButton("goforward.15", label: "Forward 15 seconds", size: 17) { music.skip(seconds: 15) }
                .disabled(music.songDuration <= 0).opacity(music.songDuration > 0 ? 1 : 0.35)
        case .none:
            Color.clear.frame(height: 32).accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var homePage: some View {
        if editingCustomTimer {
            customTimerEditor
        } else {
            timerHomePage
        }
    }

    private var timerHomePage: some View {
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
                if showBatteryIndicator && battery.maxCapacity > 0 {
                    HStack(spacing: 7) {
                        if showBatteryPercentage { Text("\(batteryPercent)%") }
                        Image(systemName: battery.isCharging && showPowerStatusIcons ? "battery.100.bolt" : "battery.100")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(.white.opacity(0.1), in: Capsule())
                    .accessibilityLabel("Battery \(batteryPercent) percent\(battery.isCharging ? ", charging" : "")")
                }
            }
            Spacer(minLength: 7)
            if timer.hasTimer {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().stroke(orange.opacity(0.2), lineWidth: 4)
                        Circle().trim(from: 0, to: min(1, max(0, timer.remaining(at: context.date) / max(1, timer.totalDuration))))
                            .stroke(orange, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: "timer").font(.system(size: 17)).foregroundStyle(orange)
                    }.frame(width: 49, height: 49)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(timer.formattedRemaining(at: context.date))
                            .font(.system(size: 25, weight: .semibold)).monospacedDigit().foregroundStyle(orange)
                        Text(timer.remaining(at: context.date) == 0 ? "Time's up · Island timer" : (timer.isPaused ? "Paused · Island timer" : "Island timer"))
                            .font(.system(size: 11)).foregroundStyle(.gray)
                    }
                    Spacer(minLength: 0)
                    if timer.remaining(at: context.date) > 0 {
                        Button { timer.isPaused ? timer.resume() : timer.pause() } label: {
                            Image(systemName: timer.isPaused ? "play.fill" : "pause.fill")
                                .frame(width: 36, height: 36).background(orange.opacity(0.18), in: Circle())
                                .foregroundStyle(orange)
                        }.accessibilityLabel(timer.isPaused ? "Resume timer" : "Pause timer")
                    }
                    Button { timer.cancel() } label: {
                        Image(systemName: "xmark").frame(width: 36, height: 36)
                            .background(.white.opacity(0.1), in: Circle())
                    }.accessibilityLabel("Cancel timer")
                }.buttonStyle(IslandPressStyle())
            } else {
                Text("START ISLAND TIMER").font(.system(size: 10, weight: .semibold)).tracking(1.0).foregroundStyle(.gray)
                HStack(spacing: 6) {
                    ForEach([1, 5, 10, 30], id: \.self) { minutes in
                        Button { timer.start(minutes: minutes) } label: {
                            (Text("\(minutes)").font(.system(size: 16, weight: .semibold)) + Text(" min").font(.system(size: 10, weight: .semibold)))
                                .frame(maxWidth: .infinity).frame(height: 42)
                                .background(orange.opacity(0.17), in: Capsule())
                        }.buttonStyle(IslandPressStyle()).foregroundStyle(orange)
                            .accessibilityLabel("Start \(minutes) minute island timer")
                    }
                    Button { editingCustomTimer = true } label: {
                        Image(systemName: "plus").font(.system(size: 16, weight: .semibold))
                            .frame(width: 40, height: 42).background(orange.opacity(0.17), in: Capsule())
                    }.buttonStyle(IslandPressStyle()).foregroundStyle(orange)
                        .accessibilityLabel("Custom timer").help("Custom timer")
                }.padding(.top, 7)
            }
        }.frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private var customTimerEditor: some View {
        VStack(spacing: 6) {
            HStack {
                Button { editingCustomTimer = false } label: {
                    Image(systemName: "chevron.left").frame(width: 24, height: 24)
                }.accessibilityLabel("Back")
                Text("Custom timer").font(.system(size: 14, weight: .semibold))
                Spacer()
                Button("Start") {
                    let seconds = customHours * 3600 + customMinutes * 60 + customSeconds
                    timer.start(seconds: TimeInterval(seconds))
                    editingCustomTimer = false
                }
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(orange)
                .disabled(customHours == 0 && customMinutes == 0 && customSeconds == 0)
            }
            HStack(spacing: 16) {
                customTimeColumn("hours", value: $customHours, max: 23)
                Text(":").font(.system(size: 20, weight: .medium))
                customTimeColumn("minutes", value: $customMinutes, max: 59)
                Text(":").font(.system(size: 20, weight: .medium))
                customTimeColumn("seconds", value: $customSeconds, max: 59)
            }.frame(maxWidth: .infinity)
        }
        .buttonStyle(IslandPressStyle())
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func customTimeColumn(_ label: String, value: Binding<Int>, max: Int) -> some View {
        VStack(spacing: 1) {
            Button { value.wrappedValue = min(max, value.wrappedValue + 1) } label: {
                Image(systemName: "chevron.up").frame(width: 38, height: 21).contentShape(Rectangle())
            }.accessibilityLabel("Increase \(label)")
            Text(String(format: "%02d", value.wrappedValue)).font(.system(size: 20, weight: .semibold)).monospacedDigit()
            Button { value.wrappedValue = Swift.max(0, value.wrappedValue - 1) } label: {
                Image(systemName: "chevron.down").frame(width: 38, height: 21).contentShape(Rectangle())
            }.accessibilityLabel("Decrease \(label)")
            Text(label.uppercased()).font(.system(size: 8, weight: .medium)).foregroundStyle(.gray)
        }
    }

    private func openClock() {
        let clock = URL(fileURLWithPath: "/System/Applications/Clock.app")
        NSWorkspace.shared.openApplication(at: clock, configuration: NSWorkspace.OpenConfiguration())
    }

    private var footer: some View {
        ZStack {
            HStack(spacing: 2) {
                pageButton(.music, label: "Now playing")
                pageButton(.home, label: "Clock and island timer")
                if shelfEnabled { pageButton(.shelf, label: "Shelf") }
                if showCalendar { pageButton(.calendar, label: "Calendar and reminders") }
                if showMirror && webcam.cameraAvailable { pageButton(.mirror, label: "Mirror") }
                pageButton(.system, label: "System and running apps")
            }
            HStack {
                if shelfEnabled {
                    Button { selectPage(.shelf) } label: {
                        Image(systemName: "tray").frame(width: 24, height: 24).contentShape(Rectangle())
                    }.accessibilityLabel("Open Shelf").help("Open Shelf")
                }
                Spacer()
                Button { openClock() } label: {
                    Image(systemName: "clock").frame(width: 24, height: 24).contentShape(Rectangle())
                }.accessibilityLabel("Open Apple Clock").help("Open Apple Clock")
                if showSettingsIcon {
                    Button { SettingsWindowController.shared.showWindow() } label: {
                        Image(systemName: "gearshape").frame(width: 24, height: 24).contentShape(Rectangle())
                    }.accessibilityLabel("Settings").help("Settings")
                }
            }
        }
        .font(.system(size: 10)).foregroundStyle(.gray)
        .buttonStyle(IslandPressStyle()).padding(.horizontal, 27)
    }

    private func selectPage(_ target: Page) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            page = target
            lastPage = target.rawValue
            coordinator.currentView = target == .shelf ? .shelf : .home
        }
    }

    private func pageButton(_ target: Page, label: String) -> some View {
        Button { selectPage(target) } label: {
            Circle().fill(page == target ? .white : .gray.opacity(0.6)).frame(width: 6, height: 6)
                .frame(width: 20, height: 24).contentShape(Rectangle())
        }.accessibilityLabel(label).help(label)
    }

    private func mediaButton(_ icon: String, label: String, size: CGFloat, color: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).font(.system(size: size, weight: .semibold)).foregroundStyle(color).frame(width: 32, height: 32) }
            .buttonStyle(IslandPressStyle()).accessibilityLabel(label).help(label)
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let value = seconds.isFinite ? max(0, Int(seconds)) : 0
        if value >= 3600 { return String(format: "%d:%02d:%02d", value / 3600, (value / 60) % 60, value % 60) }
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
