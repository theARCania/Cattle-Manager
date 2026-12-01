import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cattle.dart';
import '../utils/date_formatting.dart';
import 'edit_animal_screen.dart';
import 'workflow_screens.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    required this.onOpenHerd,
    required this.onOpenAnimal,
    super.key,
  });

  final ValueChanged<String> onOpenHerd;
  final ValueChanged<Cattle> onOpenAnimal;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FarmController>();
    final animals = controller.cattle;
    final active = animals.where((animal) => animal.isActive).toList();
    final milking = active
        .where((animal) => animal.lifeStage.startsWith('Milking'))
        .length;
    final dry = active
        .where((animal) => animal.lifeStage.startsWith('Dry'))
        .length;
    final young = active
        .where(
          (animal) => const {
            'Heifer',
            'F-Weaner',
            'F-Calf',
            'M-Weaner',
            'M-Calf',
          }.contains(animal.lifeStage),
        )
        .length;

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Text(
            'Your herd at a glance',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'A simple, offline snapshot of your farm.',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Colors.black54),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 12) / 2;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _KpiCard(
                    width: width,
                    label: 'Active herd',
                    value: active.length.toString(),
                    icon: Icons.pets,
                    color: const Color(0xFFE8F1EB),
                    onTap: () => onOpenHerd('All'),
                  ),
                  _KpiCard(
                    width: width,
                    label: 'Milking',
                    value: milking.toString(),
                    icon: Icons.water_drop_outlined,
                    color: const Color(0xFFEAF1F7),
                    onTap: () => onOpenHerd('Milking'),
                  ),
                  _KpiCard(
                    width: width,
                    label: 'Dry',
                    value: dry.toString(),
                    icon: Icons.spa_outlined,
                    color: const Color(0xFFFFF1DF),
                    onTap: () => onOpenHerd('Dry'),
                  ),
                  _KpiCard(
                    width: width,
                    label: 'Young stock',
                    value: young.toString(),
                    icon: Icons.child_care_outlined,
                    color: const Color(0xFFF2EAF4),
                    onTap: () => onOpenHerd('Calves & Heifers'),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          _SectionHeading(
            title: 'Herd breakdown',
            trailing: TextButton(
              onPressed: () => onOpenHerd('All'),
              child: const Text('View all'),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final stage in const [
                    'Milking',
                    'Milking-AI',
                    'Milking-Pregnant',
                    'Dry',
                    'Dry-AI',
                    'Dry-Pregnant',
                    'Heifer',
                    'F-Weaner',
                    'F-Calf',
                    'M-Weaner',
                    'M-Calf',
                    'Bull',
                  ])
                    _StageChip(
                      label: stage,
                      count: active
                          .where((animal) => animal.lifeStage == stage)
                          .length,
                      onTap: () => onOpenHerd(stage),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          _SectionHeading(
            title: 'Today & upcoming',
            trailing: Text('${controller.alerts.length} alerts'),
          ),
          const SizedBox(height: 8),
          if (controller.alerts.isEmpty)
            const _EmptyCard(
              icon: Icons.event_available_outlined,
              title: 'Nothing due soon',
              subtitle: 'Pregnancy checks and care reminders will appear here.',
            )
          else
            ...controller.alerts.take(8).map((alert) {
              final cattleId = alert['cattle_id'] as String?;
              final animal = animals
                  .where((item) => item.id == cattleId)
                  .firstOrNull;
              final alertType =
                  alert['alert_type'] as String? ?? 'Farm reminder';
              final date = switch (alertType) {
                'Pregnancy check' => alert['pd_check_date'] as String?,
                'Expected calving' ||
                'Dry-off reminder' => alert['expected_calving_date'] as String?,
                _ => alert['next_due_date'] as String?,
              };
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: animal == null ? null : () => onOpenAnimal(animal),
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFFFF1DF),
                    foregroundColor: const Color(0xFF9A5A19),
                    child: Icon(
                      alertType == 'Medical due'
                          ? Icons.medical_services_outlined
                          : Icons.event_note,
                    ),
                  ),
                  title: Text(
                    '$alertType • ${alert['name'] ?? 'Animal'}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${alert['tag_number'] ?? 'No tag'}  ·  ${displayDate(date)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                ),
              );
            }),
          const SizedBox(height: 18),
          _SectionHeading(title: 'Quick actions'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ActionCard(
                  icon: Icons.water_drop_outlined,
                  label: 'Bulk milk entry',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BulkMilkingScreen(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionCard(
                  icon: Icons.add_circle_outline,
                  label: 'Add animal',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const EditAnimalScreen(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (controller.isLoading) const LinearProgressIndicator(),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final double width;
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: color,
                child: Icon(icon, color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      ?trailing,
    ],
  );
}

class _StageChip extends StatelessWidget {
  const _StageChip({
    required this.label,
    required this.count,
    required this.onTap,
  });

  final String label;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      ActionChip(label: Text('$label  $count'), onPressed: onTap);
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Icon(icon, size: 32, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(subtitle, style: const TextStyle(color: Colors.black54)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
