import Foundation
import SwiftUI

@MainActor
struct ScanScreen: View {
    @ObservedObject var viewModel: ScanScreenViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseScale: CGFloat = 1

    var body: some View {
        stateContent
            .cardPageBackground()
            .transparentNavigationBar()
            .onChange(of: viewModel.isConnectionReady) { _, ready in
                // Dismiss only once GFDI is ready (.connected): the screen
                // stays up through the pairing step.
                if ready {
                    dismiss()
                }
            }
            .onAppear {
                viewModel.appear()
            }
            .onDisappear {
                viewModel.disappear()
            }
            .alert(String(localized: "Connection Error"), isPresented: errorBinding) {
                Button(String(localized: "OK")) { viewModel.dismissError() }
            } message: {
                Text(viewModel.errorAlertMessage)
            }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.dismissError() } }
        )
    }

    /// The states of the scan screen, derived by the view model.
    @ViewBuilder
    private var stateContent: some View {
        switch viewModel.scanState {
        case .bluetoothOff:
            bluetoothOffContent
        case .welcome:
            welcomeContent
        case .scanning:
            scanningContent
        case .deviceList:
            deviceListContent
        case .pairing:
            pairingContent
        }
    }

    // MARK: - Welcome

    /// Bluetooth is on, idle, and no devices are known yet: the pairing
    /// introduction with the numbered steps and the scan action. The content
    /// is vertically centered on the page: the geometry reader wraps the
    /// scroll view from the outside so it reports the page height, and the
    /// flexible spacers distribute the remaining space above and below the
    /// content (a geometry reader inside the scroll view never receives the
    /// viewport height, so the spacers would stay at their minimum).
    private var welcomeContent: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: VitalLayout.sectionGap) {
                    Spacer(minLength: 32)
                    heroIcon(systemName: "applewatch", tint: VitalPalette.ready)
                    heading(
                        title: String(localized: "Connect your watch"),
                        subtitle: String(localized: "Pair your Garmin watch to sync workouts, health, and sleep data.")
                    )
                    welcomeSteps
                    VStack(spacing: 12) {
                        Button(String(localized: "Scan for Devices")) {
                            viewModel.startScanning()
                        }
                        .prominentGlassButtonStyle()
                        Button(String(localized: "Open Settings")) {
                            viewModel.openSettings()
                        }
                        if viewModel.hasLastKnownDevice {
                            Button(String(localized: "Reconnect")) {
                                viewModel.reconnectToLastDevice()
                            }
                        }
                    }
                    Spacer(minLength: 32)
                }
                .padding(VitalLayout.screenInset)
                .frame(minHeight: geometry.size.height)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// The three numbered pairing steps of the welcome state.
    private var welcomeSteps: some View {
        VStack(alignment: .leading, spacing: 12) {
            stepRow(number: 1, text: String(localized: "Make sure Bluetooth is on"))
            stepRow(number: 2, text: String(localized: "Wear your watch"))
            stepRow(number: 3, text: String(localized: "Tap scan"))
        }
        .frame(maxWidth: 280)
    }

    private func stepRow(number: Int, text: String) -> some View {
        HStack(spacing: 12) {
            Text("\(number)")
                .font(VitalType.unit)
                .foregroundStyle(VitalPalette.readyText)
                .frame(width: VitalLayout.pillHeight, height: VitalLayout.pillHeight)
                .background(VitalPalette.ready.opacity(0.12), in: Circle())
            Text(text)
                .font(VitalType.bodyText)
                .foregroundStyle(VitalPalette.ink)
        }
    }

    // MARK: - Scanning

    /// A scan is running with no device discovered yet: the pulsing watch
    /// icon and the stop action.
    private var scanningContent: some View {
        ScrollView {
            VStack(spacing: VitalLayout.sectionGap) {
                heroIcon(systemName: "applewatch", tint: VitalPalette.ready)
                    .scaleEffect(pulseScale)
                    .onAppear {
                        startPulse()
                    }
                heading(
                    title: String(localized: "Scanning for devices"),
                    subtitle: String(localized: "Keep your Garmin watch nearby")
                )
                Button(String(localized: "Stop Scanning")) {
                    viewModel.stopScanning()
                }
                .prominentGlassButtonStyle()
            }
            .padding(VitalLayout.screenInset)
            .frame(maxWidth: .infinity)
        }
    }

    /// Starts the pulsing watch icon animation unless reduce motion is
    /// requested; with reduce motion the icon stays static.
    private func startPulse() {
        guard !reduceMotion else { return }
        pulseScale = 1
        withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
            pulseScale = 1.15
        }
    }

    // MARK: - Pairing

    /// The pairing flow presentation, derived by the view model from the
    /// pairing phase and the connection state: the bond-ask prompt with a
    /// single "Pair" action (pairing is mandatory on explicit selection;
    /// there is no skip action), the connecting/initializing/reconnecting
    /// progress, the connected confirmation, or the failure. Each phase
    /// renders one step line; the screen stays up until GFDI ready reports
    /// the connection connected.
    private var pairingContent: some View {
        ScrollView {
            VStack(alignment: .center, spacing: VitalLayout.sectionGap) {
                // Guaranteed non-nil when scanState is .pairing.
                if let presentation = viewModel.pairingPresentation {
                    heading(
                        title: presentation.title,
                        subtitle: presentation.subtitle
                    )
                    .frame(maxWidth: .infinity)
                    if let stepText = presentation.stepText {
                        Text(stepText)
                            .font(VitalType.bodyText)
                            .foregroundStyle(VitalPalette.ink2)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                    if presentation.showsPairButton {
                        Button(String(localized: "Pair")) {
                            viewModel.confirmPairing()
                        }
                        .font(VitalType.screenTitle)
                        .frame(minHeight: 56)
                        .prominentGlassButtonStyle()
                    }
                    if presentation.showsCancelButton {
                        Button(String(localized: "Cancel")) {
                            viewModel.cancelPairing()
                        }
                    }
                }
            }
            .padding(VitalLayout.screenInset)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Device list

    /// At least one device discovered: the selection list of bare rows
    /// with hairline dividers, no card surfaces.
    private var deviceListContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: VitalLayout.sectionGap) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "Select your watch"))
                        .font(VitalType.screenTitle)
                        .foregroundStyle(VitalPalette.ink)
                    Text(viewModel.discoveredCountText)
                        .font(VitalType.bodyText)
                        .foregroundStyle(VitalPalette.ink2)
                }
                VStack(spacing: 0) {
                    ForEach(Array(viewModel.deviceRows.enumerated()), id: \.offset) { index, row in
                        deviceRow(for: row)
                        if index + 1 < viewModel.deviceRows.count {
                            hairlineDivider
                        }
                    }
                }
                Button(String(localized: "Scan Again")) {
                    viewModel.startScanning()
                }
            }
            .padding(VitalLayout.screenInset)
        }
    }

    /// A discovered device row: watch icon, name, mono address, and a
    /// color-coded signal strength badge. Tapping connects to the device.
    private func deviceRow(for row: ScannedDeviceRow) -> some View {
        Button {
            viewModel.connect(toRow: row)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "applewatch")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(VitalPalette.ready)
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.name)
                        .font(VitalType.bodyText)
                        .foregroundStyle(VitalPalette.ink)
                    Text(row.idText)
                        .font(VitalType.tileValue.monospacedDigit())
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .foregroundStyle(VitalPalette.ink2)
                }
                Spacer(minLength: 8)
                StatusBadge(
                    text: row.signalText,
                    tint: SignalStrengthMapper.pillTint(for: row.rssi)
                )
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(VitalPalette.hairline)
            .frame(height: 1)
    }

    // MARK: - Bluetooth off

    /// Bluetooth is not powered on: the user must enable it before any
    /// scanning can happen.
    private var bluetoothOffContent: some View {
        ScrollView {
            VStack(spacing: VitalLayout.sectionGap) {
                heroIcon(systemName: "antenna.radiowaves.left.and.right", tint: VitalPalette.heart)
                heading(
                    title: String(localized: "Bluetooth is off"),
                    subtitle: String(localized: "Turn on Bluetooth to connect your Garmin watch")
                )
                Button(String(localized: "Open Settings")) {
                    viewModel.openSettings()
                }
                .prominentGlassButtonStyle()
            }
            .padding(VitalLayout.screenInset)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Shared state pieces

    /// Hero icon tile: an SF Symbol in a tinted rounded square, the state
    /// header signature.
    private func heroIcon(systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 40, weight: .medium))
            .foregroundStyle(tint)
            .padding(24)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 24))
    }

    /// State heading block: title over a body subtitle, centered.
    private func heading(title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(VitalType.screenTitle)
                .foregroundStyle(VitalPalette.ink)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(VitalType.bodyText)
                .foregroundStyle(VitalPalette.ink2)
                .multilineTextAlignment(.center)
        }
    }
}
