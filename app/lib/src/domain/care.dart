enum CareRole {
  caregiver('Pendamping keluarga'),
  volunteer('Relawan'),
  cadre('Kader Posyandu'),
  nurse('Perawat');

  const CareRole(this.label);
  final String label;
}

class DemoAccount {
  const DemoAccount(this.id, this.name, this.role);
  final String id;
  final String name;
  final CareRole role;
}

class Elder {
  const Elder({
    required this.id,
    required this.name,
    required this.age,
    required this.livesAlone,
    required this.assigneeId,
    required this.cadreId,
  });
  final String id;
  final String name;
  final int age;
  final bool livesAlone;
  final String assigneeId;
  final String cadreId;
}

// Jakarta has a fixed UTC+7 offset and no daylight-saving time.
DateTime jakartaTime(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 7));
String jakartaDateKey(DateTime instant) =>
    jakartaTime(instant).toIso8601String().substring(0, 10);

enum Medication {
  taken('Sudah diminum'),
  notTaken('Belum diminum'),
  notScheduled('Tidak ada jadwal');

  const Medication(this.label);
  final String label;
}

enum Nutrition {
  usual('Makan seperti biasa'),
  reduced('Makan lebih sedikit'),
  none('Belum makan');

  const Nutrition(this.label);
  final String label;
}

enum DailyCondition {
  usual('Seperti biasa'),
  complaint('Ada keluhan');

  const DailyCondition(this.label);
  final String label;
}

class DailyCheck {
  const DailyCheck({
    required this.elderId,
    required this.submittedBy,
    required this.dateKey,
    required this.medication,
    required this.nutrition,
    required this.condition,
    required this.createdAt,
  });
  final String elderId;
  final String submittedBy;
  final String dateKey;
  final Medication medication;
  final Nutrition nutrition;
  final DailyCondition condition;
  final DateTime createdAt;
  String get id => '${elderId}_$dateKey';
  bool get needsFollowUp =>
      medication == Medication.notTaken ||
      nutrition != Nutrition.usual ||
      condition == DailyCondition.complaint;
  Map<String, Object> toJson() => {
    'elder_id': elderId,
    'submitted_by_uid': submittedBy,
    'date_key': dateKey,
    'medication': medication.name,
    'nutrition': nutrition.name,
    'condition': condition.name,
    'created_at': createdAt.toUtc().toIso8601String(),
  };
  factory DailyCheck.fromJson(Map<String, dynamic> json) => DailyCheck(
    elderId: json['elder_id'] as String,
    submittedBy: json['submitted_by_uid'] as String,
    dateKey: json['date_key'] as String,
    medication: Medication.values.byName(json['medication'] as String),
    nutrition: Nutrition.values.byName(json['nutrition'] as String),
    condition: DailyCondition.values.byName(json['condition'] as String),
    createdAt: DateTime.parse(json['created_at'] as String),
  );
}

class CareException implements Exception {
  const CareException(this.message);
  final String message;
  @override
  String toString() => message;
}
