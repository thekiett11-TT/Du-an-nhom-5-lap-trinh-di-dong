class AttendanceConfig {
  final bool requireOfficeContext;
  final bool simulateValidLocation;
  final String officeWifiName;
  final bool globalDualFactorEnabled;
  final bool simulateOfflineMode;
  final int pinAnomalyThreshold;
  final int maxFaceRetriesBeforePin;
  final int faceFallbackTimeoutSeconds;

  const AttendanceConfig({
    this.requireOfficeContext = true,
    this.simulateValidLocation = true,
    this.officeWifiName = 'OFFICE_5G_INTERNAL',
    this.globalDualFactorEnabled = false,
    this.simulateOfflineMode = false,
    this.pinAnomalyThreshold = 2,
    this.maxFaceRetriesBeforePin = 3,
    this.faceFallbackTimeoutSeconds = 5,
  });

  AttendanceConfig copyWith({
    bool? requireOfficeContext,
    bool? simulateValidLocation,
    String? officeWifiName,
    bool? globalDualFactorEnabled,
    bool? simulateOfflineMode,
    int? pinAnomalyThreshold,
    int? maxFaceRetriesBeforePin,
    int? faceFallbackTimeoutSeconds,
  }) {
    return AttendanceConfig(
      requireOfficeContext: requireOfficeContext ?? this.requireOfficeContext,
      simulateValidLocation:
          simulateValidLocation ?? this.simulateValidLocation,
      officeWifiName: officeWifiName ?? this.officeWifiName,
      globalDualFactorEnabled:
          globalDualFactorEnabled ?? this.globalDualFactorEnabled,
      simulateOfflineMode: simulateOfflineMode ?? this.simulateOfflineMode,
      pinAnomalyThreshold: pinAnomalyThreshold ?? this.pinAnomalyThreshold,
      maxFaceRetriesBeforePin:
          maxFaceRetriesBeforePin ?? this.maxFaceRetriesBeforePin,
      faceFallbackTimeoutSeconds:
          faceFallbackTimeoutSeconds ?? this.faceFallbackTimeoutSeconds,
    );
  }

  Map<String, dynamic> toJson() => {
        'requireOfficeContext': requireOfficeContext,
        'simulateValidLocation': simulateValidLocation,
        'officeWifiName': officeWifiName,
        'globalDualFactorEnabled': globalDualFactorEnabled,
        'simulateOfflineMode': simulateOfflineMode,
        'pinAnomalyThreshold': pinAnomalyThreshold,
        'maxFaceRetriesBeforePin': maxFaceRetriesBeforePin,
        'faceFallbackTimeoutSeconds': faceFallbackTimeoutSeconds,
      };

  factory AttendanceConfig.fromJson(Map<String, dynamic> json) {
    return AttendanceConfig(
      requireOfficeContext: json['requireOfficeContext'] as bool? ?? true,
      simulateValidLocation: json['simulateValidLocation'] as bool? ?? true,
      officeWifiName: json['officeWifiName'] as String? ?? 'OFFICE_5G_INTERNAL',
      globalDualFactorEnabled:
          json['globalDualFactorEnabled'] as bool? ?? false,
      simulateOfflineMode: json['simulateOfflineMode'] as bool? ?? false,
      pinAnomalyThreshold: json['pinAnomalyThreshold'] as int? ?? 2,
      maxFaceRetriesBeforePin: json['maxFaceRetriesBeforePin'] as int? ?? 3,
      faceFallbackTimeoutSeconds:
          json['faceFallbackTimeoutSeconds'] as int? ?? 5,
    );
  }
}
