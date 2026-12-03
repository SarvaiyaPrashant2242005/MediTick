import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:meditick/core/utils/auth_validators.dart';
import 'package:meditick/core/utils/time_format.dart';
import 'package:meditick/features/medicines/widgets/medicine_photo_preview.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/medicine_frequency.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/providers/service_providers.dart';

class PickedMedicinePhoto {
  const PickedMedicinePhoto({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;
}

typedef MedicineImagePickCallback =
    Future<PickedMedicinePhoto?> Function(ImageSource source);

class AddEditMedicineScreen extends ConsumerStatefulWidget {
  const AddEditMedicineScreen({
    super.key,
    this.existing,
    this.onPickMedicineImage,
  });

  final Medicine? existing;
  final MedicineImagePickCallback? onPickMedicineImage;

  @override
  ConsumerState<AddEditMedicineScreen> createState() =>
      _AddEditMedicineScreenState();
}

class _AddEditMedicineScreenState extends ConsumerState<AddEditMedicineScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _dosageCtrl;
  late final TextEditingController _instructionsCtrl;
  late final TextEditingController _intervalCtrl;

  late String _unit;
  late MedicineFrequency _frequency;
  late List<String> _scheduleTimes;
  late Set<int> _weekdays;
  late DateTime _startDate;
  DateTime? _endDate;
  late int _colorValue;
  String? _photoBase64;
  String? _photoError;
  bool _saving = false;
  bool _saved = false;

  static const _quickPresetTimes = ['08:00', '13:00', '20:00'];

  bool get _hasUnsavedChanges {
    if (_saved) return false;
    final m = widget.existing;
    if (m == null) {
      return _nameCtrl.text.trim().isNotEmpty ||
          _dosageCtrl.text.trim() != '1' ||
          _instructionsCtrl.text.trim().isNotEmpty ||
          _unit != 'tablet' ||
          _frequency != MedicineFrequency.daily ||
          _scheduleTimes.isNotEmpty ||
          _photoBase64 != null;
    }
    return _nameCtrl.text != m.name ||
        _dosageCtrl.text != m.dosage ||
        _instructionsCtrl.text != (m.instructions ?? '') ||
        _unit != m.unit ||
        _frequency != m.frequency ||
        _colorValue != m.colorValue ||
        _photoBase64 != m.photoBase64 ||
        !listEquals(_scheduleTimes, m.scheduleTimes);
  }

  Future<bool> _confirmDiscard() async {
    if (!_hasUnsavedChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard Unsaved Changes?'),
        content: const Text(
          'Your medicine changes have not been saved. Discard and go back?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard == true;
  }

  static const _units = ['tablet', 'capsule', 'ml', 'drops', 'puff', 'mg'];
  static const _colors = [
    0xFF0D9488,
    0xFF2563EB,
    0xFF7C3AED,
    0xFFDB2777,
    0xFFD97706,
    0xFF059669,
  ];
  static const _weekdayLabels = {
    1: 'Mon',
    2: 'Tue',
    3: 'Wed',
    4: 'Thu',
    5: 'Fri',
    6: 'Sat',
    7: 'Sun',
  };

  @override
  void initState() {
    super.initState();
    final m = widget.existing;
    final draft = m == null
        ? ref.read(settingsRepositoryProvider).getMedicineDraft()
        : null;
    _nameCtrl = TextEditingController(
      text: m?.name ?? (draft?['name'] as String?) ?? '',
    );
    _dosageCtrl = TextEditingController(
      text: m?.dosage ?? (draft?['dosage'] as String?) ?? '1',
    );
    _instructionsCtrl = TextEditingController(
      text: m?.instructions ?? (draft?['instructions'] as String?) ?? '',
    );
    _intervalCtrl = TextEditingController(
      text: '${m?.intervalDays ?? (draft?['intervalDays'] as int?) ?? 2}',
    );
    _unit = m?.unit ?? (draft?['unit'] as String?) ?? 'tablet';
    _frequency = m?.frequency ?? MedicineFrequency.daily;
    final draftTimes = (draft?['scheduleTimes'] as List<dynamic>?)
        ?.map((e) => e.toString())
        .toList();
    _scheduleTimes = List<String>.from(
      m?.scheduleTimes ?? draftTimes ?? const [],
    );
    _weekdays = Set<int>.from(m?.weekdays ?? const [1, 2, 3, 4, 5, 6, 7]);
    _startDate = m?.startDate ?? DateTime.now();
    _endDate = m?.endDate;
    _colorValue = m?.colorValue ?? _colors.first;
    _photoBase64 = m?.photoBase64;

    if (m == null) {
      _nameCtrl.addListener(_persistDraft);
      _dosageCtrl.addListener(_persistDraft);
      _instructionsCtrl.addListener(_persistDraft);
      _intervalCtrl.addListener(_persistDraft);
    }
  }

  void _persistDraft() {
    if (_saved || widget.existing != null) return;
    unawaited(
      ref.read(settingsRepositoryProvider).saveMedicineDraft({
        'name': _nameCtrl.text,
        'dosage': _dosageCtrl.text,
        'instructions': _instructionsCtrl.text,
        'intervalDays': int.tryParse(_intervalCtrl.text.trim()) ?? 2,
        'unit': _unit,
        'scheduleTimes': _scheduleTimes,
      }),
    );
  }

  @override
  void dispose() {
    if (widget.existing == null) {
      _nameCtrl.removeListener(_persistDraft);
      _dosageCtrl.removeListener(_persistDraft);
      _instructionsCtrl.removeListener(_persistDraft);
      _intervalCtrl.removeListener(_persistDraft);
    }
    _nameCtrl.dispose();
    _dosageCtrl.dispose();
    _instructionsCtrl.dispose();
    _intervalCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickOrEditTime({int? editIndex}) async {
    final initial = editIndex != null
        ? parseScheduleTime(_scheduleTimes[editIndex])
        : const TimeOfDay(hour: 9, minute: 0);

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (ctx, child) {
        return MediaQuery(
          data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: false),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
    if (picked == null || !mounted) return;

    final formatted = formatTimeOfDay24h(picked);
    final updated = List<String>.from(_scheduleTimes);
    if (editIndex != null) {
      if (updated.asMap().entries.any(
        (e) => e.key != editIndex && e.value == formatted,
      )) {
        updated.removeAt(editIndex);
      } else {
        updated[editIndex] = formatted;
      }
    } else if (!updated.contains(formatted)) {
      updated.add(formatted);
    }
    updated.sort();
    setState(() => _scheduleTimes = updated);
    _persistDraft();
  }

  void _togglePresetTime(String hhMm) {
    final updated = List<String>.from(_scheduleTimes);
    if (updated.contains(hhMm)) {
      updated.remove(hhMm);
    } else {
      updated.add(hhMm);
      updated.sort();
    }
    setState(() => _scheduleTimes = updated);
    _persistDraft();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    setState(() => _photoError = null);
    PickedMedicinePhoto? picked;
    try {
      if (widget.onPickMedicineImage != null) {
        picked = await widget.onPickMedicineImage!(source);
      } else {
        final xFile = await ImagePicker().pickImage(
          source: source,
          maxWidth: 480,
          maxHeight: 480,
          imageQuality: 78,
        );
        if (xFile != null) {
          final bytes = await xFile.readAsBytes();
          picked = PickedMedicinePhoto(fileName: xFile.name, bytes: bytes);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _photoError = 'Unable to load image: $e');
      }
      return;
    }

    if (picked == null || !mounted) return;
    final validationError = AuthValidators.validateProfileImageFile(
      fileName: picked.fileName,
      byteLength: picked.bytes.length,
    );
    if (validationError != null) {
      setState(() => _photoError = validationError);
      return;
    }

    setState(() {
      _photoBase64 = base64Encode(picked!.bytes);
      _photoError = null;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_frequency != MedicineFrequency.asNeeded && _scheduleTimes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one reminder time.')),
      );
      return;
    }
    if (_frequency == MedicineFrequency.specificDays && _weekdays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one weekday.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final controller = ref.read(mediTickControllerProvider);
      final interval = int.tryParse(_intervalCtrl.text.trim()) ?? 2;

      if (widget.existing == null) {
        await controller.addMedicine(
          name: _nameCtrl.text,
          dosage: _dosageCtrl.text,
          unit: _unit,
          instructions: _instructionsCtrl.text,
          frequency: _frequency,
          scheduleTimes: _frequency == MedicineFrequency.asNeeded
              ? const []
              : _scheduleTimes,
          weekdays: _weekdays.toList()..sort(),
          intervalDays: interval < 1 ? 1 : interval,
          startDate: _startDate,
          endDate: _endDate,
          colorValue: _colorValue,
          photoBase64: _photoBase64,
        );
      } else {
        await controller.updateMedicine(
          widget.existing!.copyWith(
            name: _nameCtrl.text,
            dosage: _dosageCtrl.text,
            unit: _unit,
            instructions: _instructionsCtrl.text.trim().isEmpty
                ? null
                : _instructionsCtrl.text.trim(),
            clearInstructions: _instructionsCtrl.text.trim().isEmpty,
            frequency: _frequency,
            scheduleTimes: _frequency == MedicineFrequency.asNeeded
                ? const []
                : _scheduleTimes,
            weekdays: _weekdays.toList()..sort(),
            intervalDays: interval < 1 ? 1 : interval,
            startDate: _startDate,
            endDate: _endDate,
            clearEndDate: _endDate == null,
            colorValue: _colorValue,
            photoBase64: _photoBase64,
            clearPhotoBase64: _photoBase64 == null,
          ),
        );
      }

      if (mounted) {
        _saved = true;
        if (widget.existing == null) {
          await ref.read(settingsRepositoryProvider).saveMedicineDraft(null);
        }
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final dangerColor = isDark ? Colors.red.shade300 : Colors.red.shade700;

    return PopScope(
      canPop: _saved || !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) {
          if (widget.existing == null) {
            await ref.read(settingsRepositoryProvider).saveMedicineDraft(null);
          }
          navigator.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(isEdit ? 'Edit Medicine' : 'Add Medicine')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          MedicinePhotoAvatar(
                            medicineName: _nameCtrl.text.trim().isEmpty
                                ? 'Medicine Photo'
                                : _nameCtrl.text.trim(),
                            accentColor: Color(_colorValue),
                            photoBase64: _photoBase64,
                            subtitle: _instructionsCtrl.text.trim(),
                            size: 64,
                            borderRadius: 16,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Medicine Photo',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _photoBase64 != null
                                      ? 'Tap photo to preview full size'
                                      : 'Add a pill or bottle photo so you recognize it fast',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _pickPhoto(ImageSource.camera),
                            icon: const Icon(
                              Icons.photo_camera_outlined,
                              size: 18,
                            ),
                            label: const Text('Camera'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _pickPhoto(ImageSource.gallery),
                            icon: const Icon(
                              Icons.photo_library_outlined,
                              size: 18,
                            ),
                            label: const Text('Gallery'),
                          ),
                          if (_photoBase64 != null)
                            TextButton.icon(
                              onPressed: _saving
                                  ? null
                                  : () => setState(() => _photoBase64 = null),
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: dangerColor,
                              ),
                              label: Text(
                                'Remove',
                                style: TextStyle(color: dangerColor),
                              ),
                            ),
                        ],
                      ),
                      if (_photoError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _photoError!,
                          style: TextStyle(fontSize: 12, color: dangerColor),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Medicine Name',
                  hintText: 'e.g., Metformin',
                ),
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() {}),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _dosageCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Dosage',
                        hintText: 'e.g., 500 mg or 1',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter dosage'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _units.contains(_unit)
                          ? _unit
                          : _units.first,
                      decoration: const InputDecoration(labelText: 'Unit'),
                      items: _units
                          .map(
                            (u) => DropdownMenuItem(value: u, child: Text(u)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _unit = v);
                          _persistDraft();
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _instructionsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Instructions (optional)',
                  hintText: 'e.g., Take after food',
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<MedicineFrequency>(
                initialValue: _frequency,
                decoration: const InputDecoration(
                  labelText: 'Schedule Frequency',
                ),
                items: MedicineFrequency.values
                    .map(
                      (f) => DropdownMenuItem(value: f, child: Text(f.label)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _frequency = v);
                },
              ),
              if (_frequency == MedicineFrequency.specificDays) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  children: _weekdayLabels.entries.map((entry) {
                    final selected = _weekdays.contains(entry.key);
                    return FilterChip(
                      label: Text(entry.value),
                      selected: selected,
                      onSelected: (val) {
                        setState(() {
                          if (val) {
                            _weekdays.add(entry.key);
                          } else {
                            _weekdays.remove(entry.key);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ],
              if (_frequency == MedicineFrequency.everyXDays) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _intervalCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Repeat every N days',
                  ),
                  validator: (v) {
                    final parsed = int.tryParse(v ?? '');
                    if (parsed == null || parsed < 1) {
                      return 'Enter a number >= 1';
                    }
                    return null;
                  },
                ),
              ],
              if (_frequency != MedicineFrequency.asNeeded) ...[
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Reminder Times',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          'Tap any time to edit · 12-hour format',
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    TextButton.icon(
                      onPressed: () => _pickOrEditTime(),
                      icon: const Icon(Icons.add_alarm),
                      label: const Text('Add Time'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_scheduleTimes.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.schedule_outlined,
                            color: colorScheme.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'No times set yet. Tap "Add Time" or pick a quick preset below.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _scheduleTimes.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final time = entry.value;
                      return InputChip(
                        avatar: const Icon(Icons.access_time_rounded, size: 16),
                        label: Text(formatScheduleTime12h(time)),
                        tooltip: 'Tap to edit time',
                        onPressed: () => _pickOrEditTime(editIndex: idx),
                        onDeleted: () {
                          setState(() {
                            _scheduleTimes = List<String>.from(_scheduleTimes)
                              ..removeAt(idx);
                          });
                          _persistDraft();
                        },
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _quickPresetTimes.map((preset) {
                    final selected = _scheduleTimes.contains(preset);
                    return FilterChip(
                      label: Text(formatScheduleTime12h(preset)),
                      selected: selected,
                      onSelected: (_) => _togglePresetTime(preset),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 18),
              const Text(
                'Tag Color',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
              ),
              const SizedBox(height: 8),
              Row(
                children: _colors.map((c) {
                  final selected = c == _colorValue;
                  return Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: GestureDetector(
                      onTap: () => setState(() => _colorValue = c),
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Color(c),
                        child: selected
                            ? const Icon(
                                Icons.check,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(isEdit ? 'Save Changes' : 'Save Medicine'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
