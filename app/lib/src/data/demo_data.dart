import '../domain/care.dart';

const demoAccounts = [
  DemoAccount('family_1', 'Rani · Demo', CareRole.caregiver),
  DemoAccount('family_2', 'Bima · Demo', CareRole.caregiver),
  DemoAccount('family_3', 'Dewi · Demo', CareRole.caregiver),
  DemoAccount('volunteer_1', 'Ayu · Demo', CareRole.volunteer),
  DemoAccount('volunteer_2', 'Danu · Demo', CareRole.volunteer),
  DemoAccount('cadre_1', 'Bu Ratna · Demo', CareRole.cadre),
  DemoAccount('cadre_2', 'Pak Arif · Demo', CareRole.cadre),
  DemoAccount('nurse_1', 'Perawat Nia · Demo', CareRole.nurse),
];

final demoElders = List<Elder>.unmodifiable(
  List.generate(20, (i) {
    const names = [
      'Siti Aminah',
      'Budi Santoso',
      'Sri Lestari',
      'Hadi Wijaya',
      'Wati Rahma',
      'Agus Pranoto',
      'Ratih Utami',
      'Joko Purnomo',
      'Tini Hartati',
      'Darto Saputra',
      'Rini Mulyani',
      'Slamet Riyadi',
      'Narti Wulandari',
      'Hasan Basri',
      'Yuni Astuti',
      'Sutrisno',
      'Sumarni',
      'Sukardi',
      'Lastri',
      'Wagiman',
    ];
    final assignee = i < 6
        ? 'family_1'
        : i < 12
        ? 'family_2'
        : i < 16
        ? 'family_3'
        : i < 18
        ? 'volunteer_1'
        : 'volunteer_2';
    return Elder(
      id: 'elder_${i + 1}',
      name: names[i],
      age: 65 + i % 17,
      livesAlone: i >= 16 || i == 1,
      assigneeId: assignee,
      cadreId: i < 10 ? 'cadre_1' : 'cadre_2',
    );
  }),
);
