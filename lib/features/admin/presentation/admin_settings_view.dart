import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../data/models/calendar_settings_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../booking/logic/edit_margin.dart';
import '../../booking/presentation/booking_notices.dart';
import '../../booking/providers/booking_provider.dart';
import '../providers/admin_provider.dart';
import 'admin_columns.dart';
import 'admin_frame.dart';
import 'admin_unsaved.dart';
import '../../../core/errors/error_reporting.dart';
import 'admin_deposit_section.dart';

class AdminSettingsView extends ConsumerStatefulWidget {
  const AdminSettingsView({super.key});

  @override
  ConsumerState<AdminSettingsView> createState() => _AdminSettingsViewState();
}

class _AdminSettingsViewState extends ConsumerState<AdminSettingsView> {
  final Map<String, DaySchedule> _tempHours = {};

  /// Si se está guardando el horario.
  bool _isLoading = false;
  final _hoursGuard = GlobalKey<AdminFormGuardState>();

  final List<String> _daysOrder = [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
    'sunday',
  ];

  Map<String, String> _dayNames(AppLocalizations l10n) => {
    'monday': l10n.weekdayMonday,
    'tuesday': l10n.weekdayTuesday,
    'wednesday': l10n.weekdayWednesday,
    'thursday': l10n.weekdayThursday,
    'friday': l10n.weekdayFriday,
    'saturday': l10n.weekdaySaturday,
    'sunday': l10n.weekdaySunday,
  };

  /// Si ya se copió el horario guardado a [_tempHours]. Se copia una sola
  /// vez, cuando llega el calendario, para no pisar lo que se está editando.
  bool _loaded = false;

  /// Un día que no está en el horario guardado sale cerrado, como lo trata
  /// la reserva.
  static final _closedDay = DaySchedule(
    open: '09:00',
    close: '18:00',
    isClosed: true,
  );

  /// El margen elegido mientras se guarda; después manda el guardado
  /// (RF-38, RF-39).
  int? _savingMargin;

  /// Cuántos guardados del margen terminaron: rehace el desplegable para
  /// que muestre el margen de verdad, aunque el guardado falle enseguida.
  int _marginSaves = 0;

  /// Guarda solo el margen (RF-38, RF-41). Si falla, lo dice y vuelve a
  /// mostrar el que había (RF-39).
  Future<void> _saveMargin(int minutes) async {
    setState(() => _savingMargin = minutes);
    var saved = true;
    try {
      await ref.read(adminControllerProvider).updateEditMargin(minutes);
    } catch (error, stack) {
      ref
          .read(errorReporterProvider)
          .record(error, stack, reason: 'No se pudo guardar el margen');
      saved = false;
    }
    if (!mounted) return;
    setState(() {
      _savingMargin = null;
      _marginSaves++;
    });
    showBookingMessage(
      context,
      (l10n) =>
          saved ? l10n.settingsEditMarginSaved : l10n.settingsEditMarginError,
      isError: !saved,
    );
  }

  /// Lo que se compara para saber si el horario tiene cambios sin guardar
  /// (spec 020). El margen se guarda al elegirlo: no cuenta.
  List<Object?> _snapshot() => [
    for (final day in _daysOrder) ...[
      _tempHours[day]?.open,
      _tempHours[day]?.close,
      _tempHours[day]?.isClosed,
    ],
  ];

  /// Cambia el horario de [day] a partir del que tiene ahora, no del que
  /// tenía al dibujarse el campo.
  void _setDay(String day, {String? open, String? close, bool? isClosed}) {
    final current = _tempHours[day] ?? _closedDay;
    _tempHours[day] = DaySchedule(
      open: open ?? current.open,
      close: close ?? current.close,
      isClosed: isClosed ?? current.isClosed,
    );
  }

  Future<void> _saveSettings() async {
    setState(() => _isLoading = true);

    final l10n = AppLocalizations.of(context)!;
    final currentSettings = ref.read(calendarSettingsProvider).value;
    if (currentSettings != null) {
      final newSettings = CalendarSettingsModel(
        openingHours: _tempHours,
        globalSlotDurationMinutes: currentSettings.globalSlotDurationMinutes,
        blockedDates: currentSettings.blockedDates,
      );

      final sent = _snapshot();
      // Antes de esperar: la admin puede irse mientras se guarda.
      final reporter = ref.read(errorReporterProvider);
      try {
        await ref.read(adminControllerProvider).updateSettings(newSettings);
        if (mounted) {
          _hoursGuard.currentState?.markSaved(sent);
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l10n.settingsSavedSuccess)));
        }
      } catch (error, stack) {
        reporter.record(error, stack, reason: 'No se pudo guardar el horario');
        // Lo escrito se queda, como cambio sin guardar, para reintentar.
        if (mounted) {
          showBookingMessage(
            context,
            (l10n) => l10n.bookingEditSaveError,
            isError: true,
          );
        }
      }
    }

    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settingsAsync = ref.watch(calendarSettingsProvider);

    if (!_loaded) {
      final settings = settingsAsync.value;
      if (settings == null) {
        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: !AdminLayout.of(context).isLarge,
            leading: adminSectionLeading(context),
            title: Text(l10n.scheduleSettingsTitle),
          ),
          // Tras un error, Riverpod reintenta solo: el error manda.
          body: settingsAsync.hasError
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: BookingLoadErrorNotice(schedule: true),
                )
              : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      }
      for (final day in _daysOrder) {
        _tempHours[day] = settings.openingHours[day] ?? _closedDay;
      }
      _loaded = true;
    }

    final dayNames = _dayNames(l10n);
    final brand = context.brand;

    Widget dayCard(String dayKey) {
      final schedule = _tempHours[dayKey] ?? _closedDay;

      return FlatCard(
        padding: const EdgeInsets.fromLTRB(18, 14, 12, 18),
        borderColor: schedule.isClosed
            ? brand.hairline
            : brand.goldHairlineSoft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // El día a la izquierda y "Cerrado" con su interruptor al
            // extremo derecho; si no caben (texto grande), "Cerrado" baja
            // a otra línea, también a la derecha. El lector de pantalla
            // lee el día, "Cerrado" y el interruptor juntos (spec 008,
            // RNF-2).
            MergeSemantics(
              child: _DayHeader(
                day: Text(
                  dayNames[dayKey]!,
                  style: AppText.serif(size: 19, color: brand.inkStrong),
                ),
                closed: Text(
                  l10n.closedLabel,
                  style: AppText.eyebrow(
                    size: 10,
                    spacing: 1.6,
                    color: schedule.isClosed ? brand.danger : brand.inkMuted,
                  ),
                ),
                toggle: Switch(
                  value: schedule.isClosed,
                  activeThumbColor: brand.danger,
                  inactiveThumbColor: brand.inkMuted,
                  onChanged: (val) {
                    setState(() => _setDay(dayKey, isClosed: val));
                  },
                ),
              ),
            ),
            if (!schedule.isClosed) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _HoursFields(
                  labels: [l10n.openingTimeLabel, l10n.closingTimeLabel],
                  first: TextFormField(
                    initialValue: schedule.open,
                    style: AppText.sans(size: 15, color: brand.inkStrong),
                    decoration: InputDecoration(
                      labelText: l10n.openingTimeLabel,
                    ),
                    onChanged: (val) => _setDay(dayKey, open: val),
                  ),
                  second: TextFormField(
                    initialValue: schedule.close,
                    style: AppText.sans(size: 15, color: brand.inkStrong),
                    decoration: InputDecoration(
                      labelText: l10n.closingTimeLabel,
                    ),
                    onChanged: (val) => _setDay(dayKey, close: val),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final scaffold = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !AdminLayout.of(context).isLarge,
        leading: adminSectionLeading(context),
        title: Text(l10n.scheduleSettingsTitle),
        actions: [
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.only(right: 20),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              tooltip: l10n.adminSave,
              icon: Icon(Icons.check, color: brand.inkStrong),
              onPressed: _saveSettings,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: AdminTwoColumns(
          gap: 24,
          first: [
            _MarginSection(
              key: ValueKey(_marginSaves),
              margin:
                  _savingMargin ?? settingsAsync.value?.editMarginMinutes ?? 0,
              onChanged: _savingMargin == null ? _saveMargin : null,
            ),
            const SizedBox(height: 24),
            // La seña y los datos de Pix (spec 014, RF-26 a RF-28).
            const AdminDepositSection(),
          ],
          second: [
            for (final (index, day) in _daysOrder.indexed) ...[
              if (index > 0) const SizedBox(height: 12),
              dayCard(day),
            ],
          ],
        ),
      ),
    );

    return AdminFormGuard(
      key: _hoursGuard,
      // El margen se guarda al elegirlo: no es un cambio sin guardar, pero
      // mientras se guarda tampoco se sale.
      saving: _isLoading || _savingMargin != null,
      snapshot: _snapshot,
      child: scaffold,
    );
  }
}

/// La apertura y el cierre de un día, en una fila. En pantalla grande, si
/// alguna etiqueta se cortaría, uno debajo del otro (spec 020, RNF-4). Los
/// campos conservan lo escrito al recolocarse.
class _HoursFields extends StatefulWidget {
  const _HoursFields({
    required this.labels,
    required this.first,
    required this.second,
  });

  final List<String> labels;
  final Widget first;
  final Widget second;

  @override
  State<_HoursFields> createState() => _HoursFieldsState();
}

class _HoursFieldsState extends State<_HoursFields> {
  static const _gap = 14.0;

  /// Márgenes de la etiqueta dentro del campo.
  static const _labelPadding = 40.0;

  /// La etiqueta de un campo con valor se ve al 75 %.
  static const _floatingScale = 0.75;

  final _firstKey = GlobalKey();
  final _secondKey = GlobalKey();

  bool _fits(BuildContext context, double fieldWidth) {
    final style = Theme.of(context).inputDecorationTheme.labelStyle;
    return widget.labels.every((label) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width * _floatingScale + _labelPadding <= fieldWidth;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isLarge = AdminLayout.of(context).isLarge;
    final first = KeyedSubtree(key: _firstKey, child: widget.first);
    final second = KeyedSubtree(key: _secondKey, child: widget.second);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (isLarge && !_fits(context, (constraints.maxWidth - _gap) / 2)) {
          return Column(
            children: [
              first,
              const SizedBox(height: _gap),
              second,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: _gap),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}

/// El nombre de un margen: "Sin margen", en horas o, si no es una de las
/// opciones, en horas y minutos (RF-36, RF-37).
String marginLabel(AppLocalizations l10n, int minutes) {
  if (minutes == 0) return l10n.settingsEditMarginNone;
  final parts = marginParts(minutes);
  return parts.minutes == 0
      ? l10n.settingsEditMarginHours(parts.hours)
      : l10n.settingsEditMarginCustom(parts.hours, parts.minutes);
}

/// "Margen de edición": su explicación y el desplegable de las opciones
/// (spec 008, RF-36 a RF-39). Sin [onChanged], mientras se guarda, no se
/// puede cambiar.
class _MarginSection extends StatelessWidget {
  const _MarginSection({
    super.key,
    required this.margin,
    required this.onChanged,
  });

  final int margin;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final onChanged = this.onChanged;

    return FlatCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      borderColor: brand.goldHairlineSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.settingsEditMarginTitle,
            style: AppText.serif(size: 19, color: brand.inkStrong),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.settingsEditMarginHelp,
            style: AppText.sans(size: 14, color: brand.inkMuted),
          ),
          const SizedBox(height: 12),
          // Rehace el campo cuando el margen cambia desde fuera: al volver al
          // que había tras un error o al llegar el guardado.
          KeyedSubtree(
            key: ValueKey(margin),
            // Sin etiqueta visible (el título está encima); el lector de
            // pantalla la recibe igual.
            child: Semantics(
              label: l10n.settingsEditMarginTitle,
              child: DropdownButtonFormField<int>(
                key: const ValueKey('edit-margin'),
                initialValue: margin,
                isExpanded: true,
                items: [
                  for (final minutes in marginChoices(margin))
                    DropdownMenuItem(
                      value: minutes,
                      child: Text(
                        marginLabel(l10n, minutes),
                        style: AppText.sans(size: 15, color: brand.inkStrong),
                      ),
                    ),
                ],
                onChanged: onChanged == null
                    ? null
                    : (value) {
                        if (value != null && value != margin) onChanged(value);
                      },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// La cabecera de un día en los ajustes: [day] a la izquierda y [closed]
/// con [toggle] al extremo derecho, en una línea si caben (con al menos
/// 24 px entre ellos). Si no, [closed] y [toggle] bajan a la línea
/// siguiente, también a la derecha (spec 008, RNF-2).
class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.day,
    required this.closed,
    required this.toggle,
  });

  final Text day;
  final Text closed;
  final Widget toggle;

  /// Ancho de un `Switch` con su zona táctil de 48 px.
  static const _toggleWidth = 60.0;
  static const _minGap = 24.0;

  double _width(BuildContext context, Text text) {
    final painter = TextPainter(
      text: TextSpan(text: text.data, style: text.style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final end = Row(mainAxisSize: MainAxisSize.min, children: [closed, toggle]);
    return LayoutBuilder(
      builder: (context, constraints) {
        final needed =
            _width(context, day) +
            _minGap +
            _width(context, closed) +
            _toggleWidth;
        if (needed <= constraints.maxWidth) {
          return Row(
            children: [
              Expanded(child: day),
              end,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            day,
            Align(alignment: AlignmentDirectional.centerEnd, child: end),
          ],
        );
      },
    );
  }
}
