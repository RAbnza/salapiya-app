part of '../local/finance_domain.dart';

const nativeDebtCommands = {
  'debtImport',
  'borrowing',
  'debtPayment',
  'debtClassification',
  'debtSchedule',
  'debtPayoff',
  'debtAdjustment',
};

void planDebt(FinanceRuleContext c) {
  final s = c.s, v = c.v, op = c.operation;
  if (v['debtComponentContract'] != null && v['debtComponentContract'] != '1') {
    reject(
      'This debt record came from a different version of Salapiya. Update the app before changing it.',
    );
  }
  if (['debtImport', 'borrowing'].contains(op)) {
    c.text('lender', max: 200);
    if (![
      'personal_loan',
      'installment_loan',
      'bnpl',
      'flexible_manual',
    ].contains(c.value('debtType'))) {
      reject('Choose a debt type.');
    }
    if (c.value('principal').isNotEmpty) c.money('principal');
    // Payments before tracking (0.9, §3): a statement on the debt, never a
    // payment record. Nothing is posted for it.
    final before = c.value(debtPaymentsBeforeKey);
    if (before.isNotEmpty) {
      final n = int.tryParse(before);
      if (op != 'debtImport') {
        reject('Payments before tracking only go on a debt you already had.');
      }
      if (n == null || n < 1 || n >= debtMaxPaymentsInAll) {
        reject(
          'Enter how many payments you’d already made, as a whole number from 1 to ${debtMaxPaymentsInAll - 1}.',
          field: debtPaymentsBeforeKey,
        );
      }
      v[debtPaymentsBeforeKey] = '$n';
    }
    v['debt'] = c.old?.actionId ?? c.command.id;
    c.total = c.money('amount');
    if (op == 'debtImport' &&
        v['debtComponentContract'] == '1' &&
        c.value('outstandingPrincipal').isNotEmpty &&
        c.money('outstandingPrincipal', zero: true) > c.total) {
      reject('Principal left can’t be more than what you owe now.');
    }
    if (op == 'debtImport') {
      c.post('debt_liability', -c.total);
      c.post('equity', c.total);
      c.effects.add(
        'Adds what you owe now. No money moves, and it isn’t income or spending.',
      );
    } else {
      final withheld = c.money('withheld', zero: true),
          financed = c.money('financedFee', zero: true);
      if (withheld >= c.total || c.total + financed > maxComponent) {
        reject(
          'The fee taken out up front must be less than the amount borrowed.',
        );
      }
      c.post('debt_liability', -(c.total + financed));
      if (c.value('fundingUse') == 'purchase') {
        if (withheld != BigInt.zero) {
          reject(
            'A fee can only be taken out up front when you received cash.',
          );
        }
        c.expense(c.total);
      } else if (c.value('fundingUse') == 'cash') {
        c.cash(c.total - withheld);
      } else {
        reject('Choose how you used the loan.');
      }
      if (withheld + financed != BigInt.zero) {
        c.expense(withheld + financed, key: 'feeCategory');
      }
      c.effects.add(
        'A loan isn’t income. A fee taken out up front or added to the loan counts once.',
      );
    }
    return;
  }
  final debt = c.ref('debt', {'debtImport', 'borrowing'});
  v['debt'] = debt.actionId;
  if (c.date.compareTo(debt.date) < 0) {
    reject('Choose a date on or after the day this debt started.');
  }
  if (s.current.any(
    (r) =>
        r.id != c.old?.id &&
        financeType(r) == 'debtPayoff' &&
        r.values['debt'] == debt.actionId,
  )) {
    reject('This debt is closed, so nothing more can be logged on it.');
  }
  final liability = -financeBalance(
    s,
    'debt_liability',
    'debt',
    debt.actionId,
    excluding: c.old?.id,
  );
  final clearing = financeBalance(
    s,
    'debt_clearing',
    'debt',
    debt.actionId,
    excluding: c.old?.id,
  );
  switch (op) {
    case 'debtAdjustment':
      c.total = c.money('amount');
      c.text('reason');
      c.text('reference');
      if (c.value('verified') != 'true') {
        reject('Confirm this charge or waiver with your lender first.');
      }
      final adjustment = c.value('adjustmentKind');
      if (['recognized_charge', 'rounding_charge'].contains(adjustment)) {
        if (!['interest', 'fee', 'penalty'].contains(c.value('chargeType'))) {
          reject('Choose the kind of charge: interest, fee or penalty.');
        }
        c.post('debt_liability', -c.total);
        c.expense(c.total);
        c.source = debt.id;
      } else if ([
        'recognized_waiver',
        'rounding_waiver',
      ].contains(adjustment)) {
        if (c.total > liability) {
          reject('A waiver can’t be more than what you owe.');
        }
        if (c.value('waiverBasis') == 'imported_unknown' &&
            financeType(debt) == 'debtImport') {
          if (c.total >
              debtOpeningWaiverCapacity(s, debt, excluding: c.old?.id)) {
            reject(
              'That’s more than is left of the opening balance to waive. If it’s for a charge you logged, choose that charge.',
            );
          }
          c.post('equity', -c.total);
          c.source = debt.id;
        } else if (c.value('waiverBasis') == 'recognized_charge') {
          final charge = c.ref('chargeSource', {'debtAdjustment', 'borrowing'});
          final remaining = debtChargeRemaining(
            s,
            charge,
            excluding: c.old?.id,
          );
          if (charge.values['debt'] != debt.actionId ||
              charge.date.compareTo(c.date) > 0 ||
              !recognizedDebtCharge(charge) ||
              remaining == null ||
              c.total > remaining) {
            reject(
              'Choose an unpaid charge on this debt, and waive no more than what’s left on it. Break down any earlier payments first.',
            );
          }
          c.post(
            'expense',
            -c.total,
            category: s
                .category(
                  financeType(charge) == 'borrowing'
                      ? charge.values['feeCategory']!
                      : charge.values['category']!,
                  'expense',
                )
                .id,
          );
          c.source = charge.id;
        } else {
          reject('Choose what the waiver is for.');
        }
        c.post('debt_liability', c.total);
      } else if (adjustment == 'avoided_future') {
        c.source = debt.id;
      } else {
        reject('Choose what happened.');
      }
      c.effects.add(
        'A charge or waiver changes what you owe. No money moves, and a charge you avoided changes nothing.',
      );
    case 'debtPayment':
      c.total = c.money('amount');
      final external = c.money('externalFee', zero: true);
      final reduction = c.money('reduction', zero: true),
          interest = c.money('interest', zero: true),
          fee = c.money('fee', zero: true),
          unresolved = c.money('clearing', zero: true);
      if (sumMinor([external, reduction, interest, fee, unresolved]) !=
              c.total ||
          reduction > liability) {
        reject(
          'The amount must equal what lowers your debt, plus new charges, fees and anything still without a breakdown.',
        );
      }
      if (c.value('certainty') == 'confirmed_total') {
        if (unresolved != BigInt.zero ||
            interest != BigInt.zero ||
            fee != BigInt.zero) {
          reject(
            'If all of it lowers what you owe, new interest, fees and amounts without a breakdown must be zero. Otherwise choose the exact breakdown.',
          );
        }
      } else if (![
        'known_components',
        'unresolved',
      ].contains(c.value('certainty'))) {
        reject('Choose what this payment covers.');
      }
      c.cash(-c.total);
      c.post('debt_liability', reduction);
      c.post('debt_clearing', unresolved);
      if (interest != BigInt.zero) c.expense(interest, key: 'interestCategory');
      if (fee + external != BigInt.zero) {
        c.expense(fee + external, key: 'feeCategory');
      }
      final contractual = c.total - external;
      final allocations = debtAllocations(c.value('allocations'));
      final unapplied = c.money('unapplied', zero: true);
      if (sumMinor(allocations.values) + unapplied != contractual) {
        reject(
          'The amounts applied to due dates, plus what stays unapplied, must equal the payment.',
        );
      }
      if (allocations.isNotEmpty) {
        final schedule = c.ref('scheduleSource', {'debtSchedule'});
        if (schedule.values['debt'] != debt.actionId) {
          reject('Choose a payment from this debt’s current schedule.');
        }
        final rows = financeSchedule(schedule.values['schedule']!);
        for (final allocation in allocations.entries) {
          final row = rows.where((r) => r.id == allocation.key).firstOrNull;
          if (row == null) {
            reject('Choose a payment in the current schedule.');
          }
          final paid = sumMinor(
            s.current
                .where(
                  (r) =>
                      r.id != c.old?.id &&
                      financeType(r) == 'debtPayment' &&
                      (r.values['scheduleSource'] ?? '').isNotEmpty &&
                      s.revision(r.values['scheduleSource']!).actionId ==
                          schedule.actionId,
                )
                .map(
                  (r) =>
                      debtAllocations(r.values['allocations'] ?? '')[row.id] ??
                      BigInt.zero,
                ),
          );
          if (paid + allocation.value + row.paid > row.amount) {
            reject('That’s more than is left on this payment.');
          }
        }
      }
      c.effects.add(
        'Anything without a breakdown stays that way until you break it down. Paying a due date and lowering what you owe are tracked separately.',
      );
    case 'debtClassification':
      final payment = c.ref('payment', {'debtPayment'});
      if (payment.values['debt'] != debt.actionId ||
          payment.date.compareTo(c.date) > 0) {
        reject('Choose a payment logged on this debt.');
      }
      final reduction = c.money('reduction', zero: true),
          interest = c.money('interest', zero: true),
          fee = c.money('fee', zero: true);
      c.total = reduction + interest + fee;
      if (c.total == BigInt.zero ||
          reduction > liability ||
          c.total > clearing ||
          c.total + c.used(op, 'payment', payment.id) >
              parsePhp(payment.values['clearing']!)) {
        reject('That’s more than is left to break down, or more than you owe.');
      }
      c.text('reason');
      c.source = payment.id;
      c.post('debt_clearing', -c.total);
      c.post('debt_liability', reduction);
      if (interest != BigInt.zero) c.expense(interest, key: 'interestCategory');
      if (fee != BigInt.zero) c.expense(fee, key: 'feeCategory');
      c.effects.add(
        'This breaks down a payment you already logged. No money moves again.',
      );
    case 'debtSchedule':
      final rows = financeSchedule(c.text('schedule', max: 20000));
      if (c.old != null) {
        final formerRows = financeSchedule(c.old!.values['schedule']!);
        for (final former in formerRows) {
          final revised = rows.where((r) => r.id == former.id).firstOrNull;
          final allocated = sumMinor(
            s.current
                .where(
                  (r) =>
                      financeType(r) == 'debtPayment' &&
                      (r.values['scheduleSource'] ?? '').isNotEmpty &&
                      s.revision(r.values['scheduleSource']!).actionId ==
                          c.old!.actionId,
                )
                .map(
                  (r) =>
                      debtAllocations(
                        r.values['allocations'] ?? '',
                      )[former.id] ??
                      BigInt.zero,
                ),
          );
          if (revised == null && former.paid + allocated > BigInt.zero ||
              revised != null &&
                  (revised.paid != former.paid ||
                      revised.amount < former.paid + allocated)) {
            reject(
              'An edited schedule must keep every earlier payment and what was paid toward it.',
            );
          }
        }
        if (rows.any(
          (r) =>
              !formerRows.any((old) => old.id == r.id) && r.paid != BigInt.zero,
        )) {
          reject(
            'A new payment in the schedule can’t already show money paid.',
          );
        }
      }
      c.total = sumMinor(rows.map((r) => r.amount));
      if (s.current.any(
        (r) =>
            r.id != c.old?.id &&
            financeType(r) == op &&
            r.values['debt'] == debt.actionId,
      )) {
        reject('This debt already has a schedule. Edit that one.');
      }
      if (financeType(debt) != 'debtImport' &&
          rows.any((r) => r.paid != BigInt.zero)) {
        reject(
          'Only a debt you added with its balance can show earlier payments.',
        );
      }
      if (c.value('verified') != 'true') {
        reject('Confirm these dates and amounts with your lender first.');
      }
      c.text('reference');
      validateDebtCadence(c, rows);
      c.effects.add(
        'A schedule lists what’s due and doesn’t change what you owe. Earlier payments aren’t taken out again.',
      );
    case 'debtPayoff':
      c.total = c.money('amount', zero: true);
      final reduction = c.money('reduction', zero: true),
          waiver = c.money('waiver', zero: true),
          interest = c.money('interest', zero: true),
          fee = c.money('fee', zero: true);
      c.money('avoided', zero: true);
      if (clearing != BigInt.zero ||
          c.total != reduction + interest + fee ||
          reduction + waiver != liability) {
        reject(
          'The payoff amount must equal what you owe less any waiver, plus new interest and fees. Break down any earlier payments first.',
        );
      }
      if (c.value('verified') != 'true' ||
          c.money('providerPayoff', zero: true) != c.total) {
        reject('Confirm the payoff amount with your lender first.');
      }
      c.text('reference');
      c.text('reason');
      if (c.total != BigInt.zero) c.cash(-c.total);
      c.post('debt_liability', reduction + waiver);
      if (interest != BigInt.zero) c.expense(interest, key: 'interestCategory');
      if (fee != BigInt.zero) c.expense(fee, key: 'feeCategory');
      if (waiver != BigInt.zero) {
        if (c.value('waiverBasis') != 'imported_unknown' ||
            financeType(debt) != 'debtImport' ||
            waiver > debtOpeningWaiverCapacity(s, debt, excluding: c.old?.id)) {
          reject(
            'This waiver needs a charge to apply to, and this debt has none that fits.',
          );
        }
        c.post('equity', -waiver);
      }
      c.effects.add(
        'This closes the debt. Its old schedule stays as cancelled payments, and charges you avoided change nothing.',
      );
    default:
      reject('This debt record isn’t supported here.');
  }
  if (['debtPayment', 'debtClassification', 'debtPayoff'].contains(op)) {
    validateDebtReductionSources(c, debt);
  }
}

/// An exact range rather than an invented winner when historic reductions lack
/// principal allocation. Import original principal is not outstanding principal.
(BigInt, BigInt)? debtPrincipalRange(
  LocalSnapshot s,
  LocalRevision debt,
  String through, {
  String? excluding,
}) {
  final initial = financeType(debt) == 'borrowing'
      ? debt.amount
      : debt.values['debtComponentContract'] == '1' &&
            debt.values['outstandingPrincipal']?.isNotEmpty == true
      ? parsePhp(debt.values['outstandingPrincipal']!)
      : null;
  if (initial == null) return null;
  if (debt.date.compareTo(through) > 0) return (BigInt.zero, BigInt.zero);
  var known = BigInt.zero, unknown = BigInt.zero;
  for (final r in s.current.where(
    (r) =>
        r.id != excluding &&
        r.values['debt'] == debt.actionId &&
        r.date.compareTo(through) <= 0,
  )) {
    if (financeType(r) == 'debtPayoff') return (BigInt.zero, BigInt.zero);
    if (['debtPayment', 'debtClassification'].contains(financeType(r))) {
      final reduction = parsePhp(r.values['reduction'] ?? '0.00'),
          principal = parsePhp(
            r.values['debtComponentContract'] == '1' &&
                    r.values['principalReduction']?.isNotEmpty == true
                ? r.values['principalReduction']!
                : '0.00',
          ),
          sources = sumMinor(
            debtAllocations(
              r.values['debtComponentContract'] == '1'
                  ? r.values['reductionSources'] ?? ''
                  : '',
            ).values,
          );
      known += principal;
      unknown += reduction - principal - sources;
    }
    if (financeType(r) == 'debtAdjustment' &&
        [
          'recognized_waiver',
          'rounding_waiver',
        ].contains(r.values['adjustmentKind']) &&
        r.values['waiverBasis'] == 'imported_unknown') {
      unknown += r.amount;
    }
  }
  final upper = initial - known, lower = upper - unknown;
  return (
    lower > BigInt.zero ? lower : BigInt.zero,
    upper > BigInt.zero ? upper : BigInt.zero,
  );
}

bool recognizedDebtCharge(LocalRevision r) => financeType(r) == 'borrowing'
    ? parsePhp(r.values['financedFee']!) > BigInt.zero
    : financeType(r) == 'debtAdjustment' &&
          [
            'recognized_charge',
            'rounding_charge',
          ].contains(r.values['adjustmentKind']);

BigInt debtOpeningWaiverCapacity(
  LocalSnapshot s,
  LocalRevision debt, {
  String? excluding,
}) {
  var remaining = debt.amount;
  for (final r in s.current.where(
    (r) => r.id != excluding && r.values['debt'] == debt.actionId,
  )) {
    if ([
      'debtPayment',
      'debtClassification',
      'debtPayoff',
    ].contains(financeType(r))) {
      remaining -=
          parsePhp(r.values['reduction'] ?? '0.00') -
          (r.values['debtComponentContract'] == '1'
              ? sumMinor(
                  debtAllocations(r.values['reductionSources'] ?? '').values,
                )
              : BigInt.zero);
      if (financeType(r) == 'debtPayoff' &&
          r.values['waiverBasis'] == 'imported_unknown') {
        remaining -= parsePhp(r.values['waiver'] ?? '0.00');
      }
    }
    if (financeType(r) == 'debtAdjustment' &&
        [
          'recognized_waiver',
          'rounding_waiver',
        ].contains(r.values['adjustmentKind']) &&
        r.values['waiverBasis'] == 'imported_unknown') {
      remaining -= r.amount;
    }
  }
  return remaining > BigInt.zero ? remaining : BigInt.zero;
}

BigInt? debtChargeRemaining(
  LocalSnapshot s,
  LocalRevision charge, {
  String? excluding,
}) {
  var remaining = financeType(charge) == 'borrowing'
      ? parsePhp(charge.values['financedFee']!)
      : charge.amount;
  for (final r in s.current.where(
    (r) => r.id != excluding && r.values['debt'] == charge.values['debt'],
  )) {
    if ([
      'debtPayment',
      'debtClassification',
      'debtPayoff',
    ].contains(financeType(r))) {
      final reduction = parsePhp(r.values['reduction'] ?? '0.00'),
          principal = parsePhp(
            r.values['debtComponentContract'] == '1' &&
                    r.values['principalReduction']?.isNotEmpty == true
                ? r.values['principalReduction']!
                : '0.00',
          ),
          sources = debtAllocations(
            r.values['debtComponentContract'] == '1'
                ? r.values['reductionSources'] ?? ''
                : '',
          );
      if (r.date.compareTo(charge.date) >= 0 &&
          reduction > principal + sumMinor(sources.values)) {
        return null;
      }
      remaining -= sources[charge.id] ?? BigInt.zero;
    }
    if (financeType(r) == 'debtAdjustment' &&
        [
          'recognized_waiver',
          'rounding_waiver',
        ].contains(r.values['adjustmentKind']) &&
        r.values['chargeSource'] == charge.id) {
      remaining -= r.amount;
    }
  }
  return remaining;
}

void validateDebtReductionSources(FinanceRuleContext c, LocalRevision debt) {
  if (c.value('debtComponentContract') != '1') return;
  if (c.value('principalReduction').isEmpty &&
      c.value('reductionSources').isEmpty) {
    return;
  }
  final principal = c.value('principalReduction').isEmpty
          ? BigInt.zero
          : c.money('principalReduction', zero: true),
      sources = debtAllocations(c.value('reductionSources')),
      reduction = c.money('reduction', zero: true);
  if (principal + sumMinor(sources.values) != reduction) {
    reject(
      'Principal and charges must add up to the amount that lowers what you owe. Leave both blank if you don’t know.',
    );
  }
  final range = debtPrincipalRange(
    c.s,
    debt,
    '9999-12-31',
    excluding: c.old?.id,
  );
  if (principal > BigInt.zero && (range == null || principal > range.$1)) {
    reject(
      'That’s more principal than is left on this debt. Break down any earlier payments first.',
    );
  }
  for (final entry in sources.entries) {
    final charge = financeSource(c.s, entry.key, {
          'debtAdjustment',
          'borrowing',
        }),
        available = debtChargeRemaining(c.s, charge, excluding: c.old?.id);
    if (charge.values['debt'] != debt.actionId ||
        charge.date.compareTo(c.date) > 0 ||
        !recognizedDebtCharge(charge) ||
        available == null ||
        entry.value > available) {
      reject('That’s more than is left unpaid on that charge.');
    }
  }
}

void validateDebtProjection(FinanceRuleContext c) {
  final debt = c.v['debt'];
  if (debt == null) return;
  if (c.operation != 'debtAdjustment' &&
      c.v['debtComponentContract'] != '1' &&
      !c.s.current.any(
        (r) =>
            r.values['debt'] == debt &&
            (r.values['debtComponentContract'] == '1' ||
                financeType(r) == 'debtAdjustment'),
      )) {
    return;
  }
  final postings =
      [
            ...c.s.current
                .where((r) => r.id != c.old?.id && r.values['debt'] == debt)
                .expand((r) => r.postings),
            ...c.posts,
          ]
          .where((p) => ['debt_liability', 'debt_clearing'].contains(p.ledger))
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  var liability = BigInt.zero, clearing = BigInt.zero;
  for (var i = 0; i < postings.length; i++) {
    final p = postings[i];
    if (p.ledger == 'debt_liability') {
      liability += p.amount;
    } else {
      clearing += p.amount;
    }
    if (i + 1 == postings.length || postings[i + 1].date != p.date) {
      if (liability > BigInt.zero || clearing < BigInt.zero) {
        reject(
          'This would lower what you owe by more than you owed on that date.',
        );
      }
    }
  }
  final closed =
      c.operation == 'debtPayoff' && c.command.kind != 'financeReversal' ||
      c.s.current.any(
        (r) =>
            r.id != c.old?.id &&
            financeType(r) == 'debtPayoff' &&
            r.values['debt'] == debt,
      );
  if (closed && (liability != BigInt.zero || clearing != BigInt.zero)) {
    reject(
      'This debt’s payoff wouldn’t add up after this change. Reverse the payoff first.',
    );
  }
}

Map<String, BigInt> debtAllocations(String input) {
  if (input.trim().isEmpty) return {};
  final rows = input.trim().split('\n');
  if (rows.length > 120) reject('A payment can cover at most 120 due dates.');
  final result = <String, BigInt>{};
  for (final row in rows) {
    final pair = row.split(',').map((s) => s.trim()).toList();
    if (pair.length != 2 || pair[0].isEmpty || result.containsKey(pair[0])) {
      reject('Each due date can appear only once.');
    }
    result[pair[0]] = component(parsePhp(pair[1]), positive: true);
  }
  return result;
}

/// `once` (0.8, R6) is a debt paid back in one payment: exactly one row, no
/// interval, no split and no payment amount besides the row's own.
const debtScheduleFrequencies = {
  'once',
  'weekly',
  'monthly',
  'yearly',
  'custom',
};

/// How installment amounts were chosen: the same each time, a total divided
/// evenly, or a different amount for each payment.
const debtSplitModes = {'equal', 'divide', 'varied'};

/// The reason a schedule correction gives when it only says its amounts are
/// right (These are right, 0.9). History names it by this.
const amountsConfirmedReason = 'Confirmed payment amounts';
const debtDueSoonDays = 7;

/// Optional descriptive cadence on a debt schedule. The explicit rows remain the
/// authority for dates, amounts and allocations; legacy schedules have none.
void validateDebtCadence(FinanceRuleContext c, List<FinanceScheduleRow> rows) {
  final frequency = c.value('frequency');
  if (frequency.isEmpty) {
    if ([
      'firstDue',
      'intervalDays',
      'installmentAmount',
      'splitMode',
    ].any((k) => c.value(k).isNotEmpty)) {
      reject('Choose how often you pay.');
    }
    return;
  }
  if (!debtScheduleFrequencies.contains(frequency)) {
    reject('Choose one payment, weekly, monthly, yearly or custom.');
  }
  if (c.value('firstDue').isEmpty) {
    reject('Enter the date of your first payment.');
  }
  if (civilDate(c.value('firstDue')) != rows.first.date) {
    reject('The first due date must match the first payment in the schedule.');
  }
  if (frequency == 'once') {
    if (rows.length != 1 ||
        [
          'intervalDays',
          'splitMode',
          'installmentAmount',
        ].any((k) => c.value(k).isNotEmpty)) {
      reject('A one-time payment has exactly one date.');
    }
    return;
  }
  if (frequency == 'custom') {
    debtIntervalDays(c.value('intervalDays'));
  } else if (c.value('intervalDays').isNotEmpty) {
    reject('Days between payments only apply to a custom schedule.');
  }
  if (c.value('installmentAmount').isNotEmpty) c.money('installmentAmount');
  final split = c.value('splitMode');
  if (split.isNotEmpty && !debtSplitModes.contains(split)) {
    reject('Choose how the payments are split.');
  }
  if (split == 'varied' && c.value('installmentAmount').isNotEmpty) {
    reject('Payments of different amounts can’t have one payment amount.');
  }
}

int debtIntervalDays(String input) {
  final days = RegExp(r'^\d{1,4}$').hasMatch(input) ? int.parse(input) : 0;
  if (days < 1 || days > 3660) {
    reject('Enter a whole number of days from 1 to 3660.');
  }
  return days;
}

/// Date-only due date of occurrence [index] (0 is the anchor). Every occurrence
/// is derived from the anchor, so month-end clamping never drifts.
String debtOccurrence(
  String anchor,
  String frequency,
  int index, {
  String intervalDays = '',
}) {
  final a = DateTime.parse('${civilDate(anchor)}T00:00:00Z');
  if (index < 0) reject('Payments start on the first due date.');
  DateTime monthsLater(int months) {
    final last = DateTime.utc(a.year, a.month + months + 1, 0).day;
    return DateTime.utc(a.year, a.month + months, a.day > last ? last : a.day);
  }

  final day = switch (frequency) {
    'once' when index == 0 => a,
    'once' => reject('A one-time payment has exactly one date.'),
    'weekly' => a.add(Duration(days: 7 * index)),
    'monthly' => monthsLater(index),
    'yearly' => monthsLater(12 * index),
    'custom' => a.add(Duration(days: debtIntervalDays(intervalDays) * index)),
    _ => reject('Choose one payment, weekly, monthly, yearly or custom.'),
  };
  return civilDate(day.toIso8601String().substring(0, 10));
}

/// Splits [total] the way lenders do (0.9, §4): each payment rounded up to
/// the centavo, the last one smaller so the total is exact. ₱29,166.65 over 7
/// is ₱4,166.67 × 6 and ₱4,166.63. Schedules saved before keep their rows.
List<BigInt> debtSplitAmounts(BigInt total, int count) {
  if (count < 1 || count > 120) reject('Use 1 to 120 payments.');
  final n = BigInt.from(count);
  final each = (total + n - BigInt.one) ~/ n;
  final last = total - each * (n - BigInt.one);
  if (total <= BigInt.zero || last <= BigInt.zero || total > maxComponent) {
    reject('That amount is too small to split into that many payments.');
  }
  return [for (var i = 0; i < count; i++) i == count - 1 ? last : each];
}

/// The same amount each time (0.9, §4): every payment is [each] unless
/// [changed] gives its own amount (by index), and the last one is what's
/// left unless it was changed too. When what's left is nothing or less, the
/// amount times the count is more than the debt by a full payment or more:
/// the count or the amount is wrong. A changed last payment can leave the
/// total off; [debtTotalDifference] says by how much.
List<BigInt> debtSameAmounts(
  BigInt target,
  int count,
  BigInt each, {
  Map<int, BigInt> changed = const {},
}) {
  if (count < 1 || count > 120) reject('Use 1 to 120 payments.');
  if (each <= BigInt.zero || each > maxComponent) {
    reject('Enter an amount above zero for each payment.');
  }
  final amounts = [for (var i = 0; i < count; i++) changed[i] ?? each];
  if (!changed.containsKey(count - 1)) {
    final last = target - sumMinor(amounts.take(count - 1));
    if (last <= BigInt.zero) {
      reject(
        changed.isEmpty
            ? 'That many payments of that amount come to more than you owe by a full payment or more. Check the number of payments or the amount.'
            : 'These payments come to more than you owe before the last one. Check the number of payments or the amounts.',
        field: 'installmentAmount',
      );
    }
    amounts[count - 1] = last;
  }
  return amounts;
}

/// How far [amounts] are from [target]: zero when they add up, more than
/// zero when they're too much, less when they're short.
BigInt debtTotalDifference(Iterable<BigInt> amounts, BigInt target) =>
    sumMinor(amounts) - target;

/// Payments before tracking (0.9, §3): how many payments of a debt I was
/// already paying I'd made before I added it. It's a statement from me on
/// the debt record, never a payment record: nothing is posted, no account
/// moves, nothing shows in Activity, and no scheduled payment counts it as
/// paid. The term is these plus the schedule's rows, never stored.
const debtPaymentsBeforeKey = 'paymentsBefore';

/// The most payments in all a debt I'm already paying can have; what's left
/// still has the schedule's limit of 120.
const debtMaxPaymentsInAll = 240;

/// How many payments [debt] had before tracking; 0 when it has none, or the
/// value isn't a usable number (debts added before 0.9 have none).
int debtPaymentsBefore(LocalRevision debt) {
  final n = int.tryParse(debt.values[debtPaymentsBeforeKey] ?? '');
  return n != null && n >= 1 && n < debtMaxPaymentsInAll ? n : 0;
}

/// Payments left on a debt I'm already paying (0.9, §3): payments in all
/// minus the ones I'd already made.
int debtPaymentsLeft(int inAll, int made) {
  if (inAll < 1 || inAll > debtMaxPaymentsInAll) {
    reject(
      'Use 1 to $debtMaxPaymentsInAll payments in all.',
      field: 'paymentsInAll',
    );
  }
  if (made < 0) {
    reject(
      'Enter how many payments you’ve already made, or 0.',
      field: debtPaymentsBeforeKey,
    );
  }
  if (made >= inAll) {
    reject(
      'That’s every payment. Payments already made must be fewer than payments in all.',
      field: debtPaymentsBeforeKey,
    );
  }
  final left = inAll - made;
  if (left > 120) {
    reject(
      'That leaves more than 120 payments, the most a schedule can hold.',
      field: 'paymentsInAll',
    );
  }
  return left;
}

/// What the form works out for a debt I'm already paying (0.9, §3).
typedef DebtAlreadyPaying = ({
  /// Each payment left, the last one what's left of [owed].
  List<BigInt> amounts,

  /// The payments left at the lender's amount: [each] × left, with any
  /// changed payment counted as typed.
  BigInt workedOut,

  /// What I owe now: [workedOut] until I type the lender's own figure.
  BigInt owed,

  /// [owed] − [workedOut]: below zero when the lender's figure is less.
  BigInt difference,
});

/// The payments left of a debt I'm already paying: [left] payments of
/// [each], the last one what's left of [owed], which is the worked-out
/// figure unless the lender's statement says otherwise (the statement
/// wins). Built on the same amount each time (`debtSameAmounts`), so a
/// lower figure makes the last payment smaller, a higher one makes it
/// bigger (shown, not blocked), and one short by a full payment or more is
/// refused.
DebtAlreadyPaying debtAlreadyPaying(
  BigInt each,
  int left, {
  BigInt? owed,
  Map<int, BigInt> changed = const {},
}) {
  if (left < 1 || left > 120) reject('Use 1 to 120 payments.');
  if (each <= BigInt.zero || each > maxComponent) {
    reject(
      'Enter an amount above zero for each payment.',
      field: 'installmentAmount',
    );
  }
  final workedOut = sumMinor([
    for (var i = 0; i < left; i++) changed[i] ?? each,
  ]);
  final target = owed ?? workedOut;
  return (
    amounts: debtSameAmounts(target, left, each, changed: changed),
    workedOut: workedOut,
    owed: target,
    difference: target - workedOut,
  );
}

/// Explicit rows for review before saving, one amount per payment; never saved
/// implicitly. Labels and dates come from the cadence. [firstNumber] is the
/// first payment's number: a debt I'm already paying counts from the
/// lender's ("Installment 6" after 5 made before tracking).
String debtScheduleRows({
  required String firstDue,
  required String frequency,
  required List<BigInt> amounts,
  String intervalDays = '',
  int firstNumber = 1,
}) {
  if (amounts.isEmpty || amounts.length > 120) {
    reject('Use 1 to 120 payments.');
  }
  for (final amount in amounts) {
    if (amount <= BigInt.zero || amount > maxComponent) {
      reject('Enter an amount above zero for every payment.');
    }
  }
  return [
    for (var i = 0; i < amounts.length; i++)
      'Installment ${firstNumber + i},${debtOccurrence(firstDue, frequency, i, intervalDays: intervalDays)},${phpDecimal(amounts[i])}',
  ].join('\n');
}

/// The same amount for [count] payments.
String debtCadenceRows({
  required String firstDue,
  required String frequency,
  required String installmentAmount,
  required int count,
  String intervalDays = '',
}) {
  if (count < 1 || count > 120) reject('Use 1 to 120 payments.');
  return debtScheduleRows(
    firstDue: firstDue,
    frequency: frequency,
    amounts: List.filled(count, parsePhp(installmentAmount)),
    intervalDays: intervalDays,
  );
}

enum DebtDueStatus {
  overdue('Overdue'),
  dueToday('Due today'),
  dueSoon('Due soon'),
  upcoming('Upcoming'),
  scheduleNotSet('Schedule not set');

  const DebtDueStatus(this.label);
  final String label;
}

DebtDueStatus debtDueStatus(
  String? due,
  String today, {
  int soonDays = debtDueSoonDays,
}) {
  if (due == null) return DebtDueStatus.scheduleNotSet;
  final days = DateTime.parse('${civilDate(due)}T00:00:00Z')
      .difference(DateTime.parse('${civilDate(today)}T00:00:00Z'))
      .inDays;
  return days < 0
      ? DebtDueStatus.overdue
      : days == 0
      ? DebtDueStatus.dueToday
      : days <= soonDays
      ? DebtDueStatus.dueSoon
      : DebtDueStatus.upcoming;
}

/// Historical paid amount plus explicit due allocations from actual payments
/// on any revision of [schedule]. Unapplied money satisfies no installment.
BigInt debtInstallmentPaid(
  LocalSnapshot s,
  LocalRevision schedule,
  FinanceScheduleRow row,
  String through,
) =>
    row.paid +
    sumMinor(
      s.current
          .where(
            (r) =>
                financeType(r) == 'debtPayment' &&
                r.date.compareTo(through) <= 0 &&
                (r.values['scheduleSource'] ?? '').isNotEmpty &&
                s.revision(r.values['scheduleSource']!).actionId ==
                    schedule.actionId,
          )
          .map(
            (r) =>
                debtAllocations(r.values['allocations'] ?? '')[row.id] ??
                BigInt.zero,
          ),
    );

/// A scheduled payment that payments I logged finished (0.9, §9), or a
/// payment I logged without one ([row] null): when it was paid, the payment
/// that finished it, and what was applied to it.
typedef DebtPaidRow = ({
  FinanceScheduleRow? row,
  String paidOn,
  String record,
  BigInt amount,
});

/// The scheduled payments of [schedule] that payments logged through
/// [through] finished. The paid date is the date of the payment that
/// finished it; a payment in two parts shows when the second came. A row
/// the historical paid amount covers on its own has no date on record, like
/// payments before tracking, so it isn't listed. Rows an early payoff
/// cancelled were never finished, so they aren't either.
List<DebtPaidRow> debtRowsPaid(
  LocalSnapshot s,
  LocalRevision schedule,
  String through, {
  List<LocalRevision>? current,
}) {
  final records = current ?? s.current;
  final payments =
      records
          .where(
            (r) =>
                financeType(r) == 'debtPayment' &&
                r.date.compareTo(through) <= 0 &&
                (r.values['scheduleSource'] ?? '').isNotEmpty &&
                s.revision(r.values['scheduleSource']!).actionId ==
                    schedule.actionId,
          )
          .toList()
        ..sort(
          (a, b) => a.date != b.date
              ? a.date.compareTo(b.date)
              : a.number.compareTo(b.number),
        );
  final allocations = [
    for (final p in payments)
      (p, debtAllocations(p.values['allocations'] ?? '')),
  ];
  final result = <DebtPaidRow>[];
  for (final row in financeSchedule(schedule.values['schedule']!)) {
    final need = row.amount - row.paid;
    if (need <= BigInt.zero) continue;
    var applied = BigInt.zero;
    for (final (p, split) in allocations) {
      final part = split[row.id];
      if (part == null || part == BigInt.zero) continue;
      applied += part;
      if (applied >= need) {
        result.add((row: row, paidOn: p.date, record: p.id, amount: applied));
        break;
      }
    }
  }
  return result;
}

/// Payments logged through [through] with nothing applied to a scheduled
/// payment ("Which payment?" left open, 0.9 §9): each on its own date, with
/// what went toward the debt.
List<(LocalRevision, BigInt)> debtPaymentsWithoutRow(
  LocalSnapshot s,
  String through, {
  List<LocalRevision>? current,
}) => [
  for (final p in current ?? s.current)
    if (financeType(p) == 'debtPayment' &&
        p.date.compareTo(through) <= 0 &&
        debtAllocations(p.values['allocations'] ?? '').isEmpty)
      if (_unapplied(p) case final left when left > BigInt.zero) (p, left),
];

BigInt _unapplied(LocalRevision payment) {
  try {
    return parsePhp(payment.values['unapplied'] ?? '');
  } on FormatException {
    return BigInt.zero;
  }
}

class DebtDueSummary {
  const DebtDueSummary(
    this.schedule,
    this.open,
    this.today,
    this.soonDays, {
    this.closed = false,
  });
  final LocalRevision? schedule;

  /// A provider payoff cancels every remaining installment.
  final bool closed;

  /// Unsatisfied installments in due order with their remaining amounts.
  final List<(FinanceScheduleRow, BigInt)> open;
  final String today;
  final int soonDays;
  (FinanceScheduleRow, BigInt)? get next => open.firstOrNull;

  /// Last contractual row; not a provider maturity or payoff date.
  String? get finalScheduledDue => schedule == null
      ? null
      : financeSchedule(schedule!.values['schedule']!).last.date;
  Iterable<(FinanceScheduleRow, BigInt)> get overdue =>
      open.where((o) => o.$1.date.compareTo(today) < 0);
  BigInt get overdueAmount => sumMinor(overdue.map((o) => o.$2));

  /// Each payment has its own amount, so the next one should be confirmed:
  /// Different amount each time, or the same amount each time with some
  /// payments besides the last changed (0.9, §4). Divide evenly's smaller
  /// last payment isn't a change.
  bool get amountsVary {
    final v = schedule?.values;
    if (v == null) return false;
    if (v['splitMode'] == 'varied') return true;
    if (v['splitMode'] != 'equal') return false;
    final BigInt each;
    try {
      each = parsePhp(v['installmentAmount'] ?? '');
    } on FormatException {
      return false;
    }
    final rows = financeSchedule(v['schedule']!);
    return rows.take(rows.length - 1).any((r) => r.amount != each);
  }

  /// Amounts that vary and that I haven't said are right since they last
  /// changed (0.9, §5). Typing them, or These are right on Update payment
  /// amounts, writes `amountsConfirmed` on the schedule; a schedule saved
  /// before 0.9 has none and asks once.
  bool get amountsUnconfirmed =>
      amountsVary && (schedule?.values['amountsConfirmed'] ?? '').isEmpty;

  /// Calendar days from today to the next installment; negative when overdue.
  int? get daysUntilNext => next == null
      ? null
      : DateTime.parse('${next!.$1.date}T00:00:00Z')
            .difference(DateTime.parse('${today}T00:00:00Z'))
            .inDays;

  /// Overdue first, then due today, upcoming/soon by date, unscheduled, and
  /// finally settled or closed debts.
  int get urgencyRank => switch (status) {
    DebtDueStatus.overdue => 0,
    DebtDueStatus.dueToday => 1,
    DebtDueStatus.dueSoon || DebtDueStatus.upcoming => 2,
    DebtDueStatus.scheduleNotSet => 3,
    null => 4,
  };

  /// Null when a schedule exists but nothing remains (satisfied or closed).
  DebtDueStatus? get status => schedule == null
      ? DebtDueStatus.scheduleNotSet
      : next == null
      ? null
      : debtDueStatus(next!.$1.date, today, soonDays: soonDays);
}

DebtDueSummary debtDueSummary(
  LocalSnapshot s,
  LocalRevision debt,
  String today, {
  int soonDays = debtDueSoonDays,
}) {
  final schedule = s.current
      .where(
        (r) =>
            financeType(r) == 'debtSchedule' &&
            r.values['debt'] == debt.actionId,
      )
      .firstOrNull;
  if (schedule == null) return DebtDueSummary(null, const [], today, soonDays);
  final closed = s.current.any(
    (r) =>
        financeType(r) == 'debtPayoff' &&
        r.date.compareTo(today) <= 0 &&
        r.values['debt'] == debt.actionId,
  );
  return DebtDueSummary(
    schedule,
    [
      if (!closed)
        for (final row in financeSchedule(schedule.values['schedule']!))
          if (row.amount > debtInstallmentPaid(s, schedule, row, today))
            (row, row.amount - debtInstallmentPaid(s, schedule, row, today)),
    ],
    today,
    soonDays,
    closed: closed,
  );
}

/// Urgency ordering: most overdue first, then nearest due date.
int compareDebtUrgency(DebtDueSummary a, DebtDueSummary b) {
  final byRank = a.urgencyRank.compareTo(b.urgencyRank);
  if (byRank != 0 || a.next == null || b.next == null) return byRank;
  return a.next!.$1.date.compareTo(b.next!.$1.date);
}
