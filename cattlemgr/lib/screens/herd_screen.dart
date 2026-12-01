import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/farm_controller.dart';
import '../models/cattle.dart';
import 'edit_animal_screen.dart';

class HerdScreen extends StatefulWidget {
  const HerdScreen({
    required this.initialFilter,
    required this.onOpenAnimal,
    this.filterRevision = 0,
    super.key,
  });

  final String initialFilter;
  final int filterRevision;
  final ValueChanged<Cattle> onOpenAnimal;

  @override
  State<HerdScreen> createState() => _HerdScreenState();
}

class _HerdScreenState extends State<HerdScreen> {
  static const _filters = [
    'All',
    'Milking',
    'Dry',
    'Pregnant',
    'AI Pending Check',
    'Calves & Heifers',
    'Bulls',
    'High Sale Priority',
    'Sold',
  ];

  late String _filter;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
  }

  @override
  void didUpdateWidget(covariant HerdScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFilter != widget.initialFilter ||
        oldWidget.filterRevision != widget.filterRevision) {
      _filter = widget.initialFilter;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<FarmController>();
    final animals = controller.cattle.where(_matches).toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const EditAnimalScreen()),
          );
          await controller.refresh();
        },
        icon: const Icon(Icons.add),
        label: const Text('Add animal'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search name or tag number',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => _search = value.trim()),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _filters.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final value = _filters[index];
                return ChoiceChip(
                  label: Text(value),
                  selected: value == _filter,
                  onSelected: (_) => setState(() => _filter = value),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: controller.isLoading
                ? const Center(child: CircularProgressIndicator())
                : animals.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.search_off, size: 44),
                          const SizedBox(height: 12),
                          Text(
                            _search.isEmpty
                                ? 'No animals match this filter.'
                                : 'No animals found for “$_search”.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    itemCount: animals.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final animal = animals[index];
                      return _AnimalCard(
                        animal: animal,
                        onTap: () => widget.onOpenAnimal(animal),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  bool _matches(Cattle animal) {
    final query = _search.toLowerCase();
    final matchesText =
        query.isEmpty ||
        animal.name.toLowerCase().contains(query) ||
        (animal.tagNumber?.toLowerCase().contains(query) ?? false);
    if (!matchesText) return false;
    return switch (_filter) {
      'All' => true,
      'Milking' => animal.lifeStage.startsWith('Milking'),
      'Dry' => animal.lifeStage.startsWith('Dry'),
      'Pregnant' => animal.lifeStage.contains('Pregnant'),
      'AI Pending Check' => animal.lifeStage.endsWith('-AI'),
      'Calves & Heifers' => const {
        'Heifer',
        'F-Weaner',
        'F-Calf',
        'M-Weaner',
        'M-Calf',
      }.contains(animal.lifeStage),
      'Bulls' => animal.lifeStage == 'Bull',
      'High Sale Priority' => animal.salePriority == 'High Sale Priority',
      'Sold' => animal.lifeStage == 'Sold',
      _ => animal.lifeStage == _filter,
    };
  }
}

class _AnimalCard extends StatelessWidget {
  const _AnimalCard({required this.animal, required this.onTap});

  final Cattle animal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Text(
                  animal.tagNumber ?? '—',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      animal.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${animal.breed}  ·  Lactation ${animal.currentLactationNo}',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _StageBadge(stage: animal.lifeStage),
                        if (animal.salePriority == 'High Sale Priority')
                          const _StageBadge(stage: 'High priority'),
                      ],
                    ),
                  ],
                ),
              ),
              if (animal.latestMilkLiters != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Column(
                    children: [
                      Text(
                        animal.latestMilkLiters!.toStringAsFixed(1),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const Text('L latest', style: TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              const Icon(Icons.chevron_right, color: Colors.black45),
            ],
          ),
        ),
      ),
    );
  }
}

class StageBadge extends StatelessWidget {
  const StageBadge({required this.stage, super.key});

  final String stage;

  @override
  Widget build(BuildContext context) => _StageBadge(stage: stage);
}

class _StageBadge extends StatelessWidget {
  const _StageBadge({required this.stage});

  final String stage;

  @override
  Widget build(BuildContext context) {
    final color = stage.contains('Pregnant') || stage == 'High priority'
        ? const Color(0xFFFFF0D8)
        : stage.contains('AI')
        ? const Color(0xFFE7EEF8)
        : stage == 'Sold'
        ? const Color(0xFFF4E8E8)
        : const Color(0xFFE7F1E9);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        stage,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}
