// sourcery: AutoMockable
@MainActor
protocol LegacySyncFlushSettingUseCaseProtocol {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool)
}

// sourcery: AutoMockable
@MainActor
struct LegacySyncFlushSettingUseCase: LegacySyncFlushSettingUseCaseProtocol {
    private let repository: LegacySyncFlushSettingsRepository

    init(repository: LegacySyncFlushSettingsRepository) {
        self.repository = repository
    }

    var isEnabled: Bool {
        repository.legacySyncFlushEnabled
    }

    func setEnabled(_ enabled: Bool) {
        repository.legacySyncFlushEnabled = enabled
    }
}
