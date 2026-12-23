import Foundation
import SwiftUI

@MainActor
struct ScanScreen: View {
    @ObservedObject var viewModel: ScanScreenViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseScale: CGFloat = 1

    var body: some View {
        ZStack(alignment: .top) {
            // Applied here (outermost) so the gradient extends under the
            // status bar and the transparent navigation bar.
            FieldMeshGradient()
                .ignoresSafeArea()
            stateContent
        }
        .fieldPageBackground()
        .transparentNavigationBar()
        .onChange(of: viewModel.connectedDevice) { _, device in
            if device != nil {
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
            Text(viewModel.errorMessage ?? "")
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.dismissError() } }
        )
    }

    /// The four states of the scan screen, derived by the view model.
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
        }
    }

    // MARK: - Welcome

    /// Bluetooth is on, idle, and no devices are known yet: the pairing
    /// introduction with the numbered steps and the scan action.
    private var welcomeContent: some View {
        ScrollView {
            GeometryReader { geometry in
                VStack(spacing: FieldLayout.sectionGap) {
                    Spacer(minLength: FieldLayout.spacing32)
                    heroIcon(systemName: "applewatch", tint: FieldPalette.garminBlue)
                    heading(
                        title: String(localized: "Connect your watch"),
                        subtitle: String(localized: "Pair your Garmin watch to sync workouts, health, and sleep data.")
                    )
                    welcomeSteps
                    VStack(spacing: FieldLayout.spacing12) {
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
                    Spacer(minLength: FieldLayout.spacing32)
                }
                .padding(FieldLayout.screenInset)
                .frame(minHeight: geometry.size.height)
            }
        }
    }

    /// The three numbered pairing steps of the welcome state.
    private var welcomeSteps: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing12) {
            stepRow(number: 1, text: String(localized: "Make sure Bluetooth is on"))
            stepRow(number: 2, text: String(localized: "Wear your watch"))
            stepRow(number: 3, text: String(localized: "Tap scan"))
        }
        .frame(maxWidth: 280, alignment: .leading)
    }

    private func stepRow(number: Int, text: String) -> some View {
        HStack(spacing: FieldLayout.spacing12) {
            Text("\(number)")
                .font(FieldType.label)
                .foregroundStyle(FieldPalette.garminBlueText)
                .frame(width: FieldLayout.pillHeight, height: FieldLayout.pillHeight)
                .background(FieldPalette.garminBlue.opacity(0.12), in: Circle())
            Text(text)
                .font(FieldType.body)
                .foregroundStyle(FieldPalette.labelPrimary)
        }
    }

    // MARK: - Scanning

    /// A scan is running with no device discovered yet: the pulsing watch
    /// icon and the stop action.
    private var scanningContent: some View {
        ScrollView {
            VStack(spacing: FieldLayout.sectionGap) {
                heroIcon(systemName: "applewatch", tint: FieldPalette.garminBlue)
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
            .padding(FieldLayout.screenInset)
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

    // MARK: - Device list

    /// At least one device discovered: the selection list of bare rows
    /// with hairline dividers, no card surfaces.
    private var deviceListContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                VStack(alignment: .leading, spacing: FieldLayout.spacing4) {
                    Text(String(localized: "Select your watch"))
                        .font(FieldType.display)
                        .foregroundStyle(FieldPalette.labelPrimary)
                    Text(verbatim: localizedDeviceCount(viewModel.discoveredDevices.count))
                        .font(FieldType.body)
                        .foregroundStyle(FieldPalette.labelSecondary)
                }
                VStack(spacing: 0) {
                    ForEach(Array(viewModel.discoveredDevices.enumerated()), id: \.offset) { index, device in
                        deviceRow(for: device)
                        if index + 1 < viewModel.discoveredDevices.count {
                            hairlineDivider
                        }
                    }
                }
                Button(String(localized: "Scan Again")) {
                    viewModel.startScanning()
                }
            }
            .padding(FieldLayout.screenInset)
        }
    }

    /// A discovered device row: watch icon, name, mono address, and a
    /// color-coded signal strength pill. Tapping connects to the device.
    private func deviceRow(for device: GarminDevice) -> some View {
        Button {
            viewModel.connect(to: device)
        } label: {
            HStack(spacing: FieldLayout.spacing12) {
                Image(systemName: "applewatch")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(FieldPalette.garminBlue)
                VStack(alignment: .leading, spacing: FieldLayout.spacing4) {
                    Text(device.name ?? String(localized: "Unknown Device"))
                        .font(FieldType.body)
                        .foregroundStyle(FieldPalette.labelPrimary)
                    Text(device.id.uuidString)
                        .font(FieldType.numeric)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .foregroundStyle(FieldPalette.labelSecondary)
                }
                Spacer(minLength: FieldLayout.spacing8)
                StatusPill(
                    label: String(format: NSLocalizedString("%d dBm", comment: ""), device.rssi),
                    tint: SignalStrengthMapper.pillTint(for: device.rssi)
                )
            }
            .frame(minHeight: FieldLayout.rowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(FieldPalette.labelSecondary.opacity(0.2))
            .frame(height: 1)
    }

    // MARK: - Bluetooth off

    /// Bluetooth is not powered on: the user must enable it before any
    /// scanning can happen.
    private var bluetoothOffContent: some View {
        ScrollView {
            VStack(spacing: FieldLayout.sectionGap) {
                heroIcon(systemName: "antenna.radiowaves.left.and.right", tint: FieldPalette.red)
                heading(
                    title: String(localized: "Bluetooth is off"),
                    subtitle: String(localized: "Turn on Bluetooth to connect your Garmin watch")
                )
                Button(String(localized: "Open Settings")) {
                    viewModel.openSettings()
                }
                .prominentGlassButtonStyle()
            }
            .padding(FieldLayout.screenInset)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Shared state pieces

    /// Hero icon tile: an SF Symbol in a tinted rounded square, the Field
    /// Instrument signature for the state headers.
    private func heroIcon(systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 40, weight: .medium))
            .foregroundStyle(tint)
            .padding(FieldLayout.spacing24)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: FieldLayout.spacing24))
    }

    /// State heading block: display title over a body subtitle, centered.
    private func heading(title: String, subtitle: String) -> some View {
        VStack(spacing: FieldLayout.spacing8) {
            Text(title)
                .font(FieldType.display)
                .foregroundStyle(FieldPalette.labelPrimary)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(FieldType.body)
                .foregroundStyle(FieldPalette.labelSecondary)
                .multilineTextAlignment(.center)
        }
    }
}

/// Localized device count with the plural rules from `Plurals.stringsdict`:
/// "1 device found" for one match, "%d devices found" otherwise.
func localizedDeviceCount(_ count: Int) -> String {
    let format = NSLocalizedString(
        "device_count",
        tableName: "Plurals",
        comment: "Number of discovered devices"
    ) as NSString
    return NSString.localizedStringWithFormat(format, Int32(count)) as String
}
