import 'package:flutter/material.dart';

import 'admin_widgets.dart';
import 'clinic_common.dart';

/// Price of one unit (a clinic seat, or an independent caregiver account) for
/// both billing cycles. Everything comes from the server's `pricing` object;
/// nothing is hard-coded in the app.
class PlanPrices {
  const PlanPrices({
    required this.monthly,
    required this.yearly,
    required this.savingBirr,
    required this.savingPercent,
    required this.monthsFree,
  });

  factory PlanPrices.fromMap(Map<String, dynamic> m) => PlanPrices(
        monthly: asInt(m['monthly_birr']),
        yearly: asInt(m['yearly_birr']),
        savingBirr: asInt(m['yearly_saving_birr']),
        savingPercent: m['yearly_saving_percent'] is num ? (m['yearly_saving_percent'] as num).toDouble() : 0,
        monthsFree: asInt(m['yearly_months_free']),
      );

  final int monthly;
  final int yearly;
  final int savingBirr;
  final double savingPercent;
  final int monthsFree;

  int amount(String cycle, {int units = 1}) => (cycle == 'yearly' ? yearly : monthly) * units;
}

String cycleLabel(String cycle) => cycle == 'yearly' ? 'Yearly' : 'Monthly';

/// Monthly / Yearly choice shown as two large touch targets.
class BillingCyclePicker extends StatelessWidget {
  const BillingCyclePicker({
    super.key,
    required this.prices,
    required this.value,
    required this.onChanged,
    this.units = 1,
    this.unitName = '',
  });

  final PlanPrices prices;
  final String value;
  final ValueChanged<String> onChanged;
  final int units;

  /// e.g. "seat" -> prices are per seat; the total is shown for [units].
  final String unitName;

  @override
  Widget build(BuildContext context) {
    Widget card(String cycle) {
      final yearly = cycle == 'yearly';
      final selected = value == cycle;
      final total = prices.amount(cycle, units: units);
      final suffix = yearly ? '/ year' : '/ month';
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            key: Key('plan_cycle_$cycle'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => onChanged(cycle),
            child: Container(
              constraints: const BoxConstraints(minHeight: 96),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: selected ? AdminColors.brand.withValues(alpha: 0.08) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: selected ? AdminColors.brand : const Color(0xFFD5DBE4),
                    width: selected ? 2 : 1),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
                      size: 20, color: selected ? AdminColors.brand : AdminColors.muted),
                  const SizedBox(width: 8),
                  Text(cycleLabel(cycle), style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 8),
                Text(fmtBirr(total),
                    key: Key('plan_price_$cycle'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                Text(
                    units > 1 || unitName.isNotEmpty && units == 1
                        ? '$suffix · $units ${unitName.isEmpty ? '' : unitName}${units == 1 || unitName.isEmpty ? '' : 's'}'
                        : suffix,
                    style: const TextStyle(color: AdminColors.muted, fontSize: 12.5)),
                if (yearly && prices.monthsFree > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                      '${prices.monthsFree} months free · save ${fmtBirr(prices.savingBirr * units)}',
                      key: const Key('plan_saving'),
                      style: const TextStyle(
                          color: AdminColors.good, fontWeight: FontWeight.w700, fontSize: 12.5)),
                ],
              ]),
            ),
          ),
        ),
      );
    }

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      card('monthly'),
      const SizedBox(width: 12),
      card('yearly'),
    ]);
  }
}
