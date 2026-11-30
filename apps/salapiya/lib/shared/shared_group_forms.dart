import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import '../local/finance_domain.dart';
import '../finance/debt_cards.dart' show civilDay;
import 'shared_bill_form.dart' show lostResponseMessage, lostResponseTitle;
import 'group_tools.dart' show GroupPurpose;
import 'join_codes.dart';
import 'shared_data.dart';
import 'shared_domain.dart';
import 'shared_hub.dart';

/// Create a group and Join with a code: short forms, so a dialog on Windows
/// and a sheet on Android (§5). Ids are made when the form opens, so pressing
/// again after a lost answer repeats the same command, and the server answers
/// from its receipt.

/// Opens Create a group. Returns the new group's id.
Future<String?> showCreateGroup(BuildContext context, SharedHub hub) async {
  final form = GlobalKey<_CreateGroupState>();
  return showAdaptiveModal<String>(
    context,
    title: 'Create a group',
    purpose: ModalPurpose.choice,
    body: _CreateGroup(key: form, hub: hub),
    primary: ModalAction(
      'Add group',
      onPressed: () async => await form.currentState?.save() ?? false,
    ),
  );
}

class _CreateGroup extends StatefulWidget {
  const _CreateGroup({super.key, required this.hub});
  final SharedHub hub;
  @override
  State<_CreateGroup> createState() => _CreateGroupState();
}

class _CreateGroupState extends State<_CreateGroup> {
  late var group = newLocalId(), command = newLocalId();
  late final participant = newLocalId();
  final name = TextEditingController();
  late final display = TextEditingController(
    text: widget.hub.source().profileName,
  );
  String? nameError, displayError, problem;
  bool lost = false;

  /// "What's this group for?": it only decides which tools start on (0.8).
  GroupPurpose purpose = GroupPurpose.bills;

  @override
  void dispose() {
    name.dispose();
    display.dispose();
    super.dispose();
  }

  /// Saves, and says whether the modal can close.
  Future<bool> save() async {
    final source = widget.hub.source();
    final a = name.text.trim(), b = display.text.trim();
    setState(() {
      nameError = a.isEmpty ? 'Name your group.' : null;
      displayError = b.isEmpty ? 'Enter the name others will see.' : null;
      problem = null;
    });
    if (a.isEmpty || b.isEmpty) return false;
    try {
      await source.writer.submit(group, 'create', {
        'name': a,
        'display': b,
        'participant': participant,
        if (purpose.tools.isNotEmpty)
          'tools': [for (final t in purpose.tools) t.name],
      }, id: command);
      widget.hub.choose(group);
      return true;
    } on LocalRuleException catch (e) {
      // Refused: the next try is a new command.
      setState(() {
        problem = sharedReason(e.message);
        group = newLocalId();
        command = newLocalId();
        lost = false;
      });
    } catch (_) {
      setState(() => lost = true);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => CompactForm(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (lost) ...[
          const InlineNotice(
            lostResponseMessage,
            title: lostResponseTitle,
            tone: NoticeTone.warning,
            live: true,
          ),
          SizedBox(height: CompactForm.fieldGap(context)),
        ],
        if (problem != null) ...[
          InlineNotice(problem!, tone: NoticeTone.error, live: true),
          SizedBox(height: CompactForm.fieldGap(context)),
        ],
        HelpTextField(
          helper: 'What everyone in it will see, like "Household".',
          key: const ValueKey('group-name'),
          label: 'Group name',
          controller: name,
          required: true,
          // A lost answer freezes the values: the command must stay the same.
          readOnly: lost,
          hintText: 'Example: apartment, Boracay trip, family',
          errorText: nameError,
        ),
        SizedBox(height: CompactForm.fieldGap(context)),
        HelpTextField(
          helper: 'How the others will see you here.',
          key: const ValueKey('group-display'),
          label: 'Your name in this group',
          controller: display,
          required: true,
          readOnly: lost,
          errorText: displayError,
        ),
        SizedBox(height: CompactForm.fieldGap(context)),
        OptionPicker<GroupPurpose>(
          key: const ValueKey('group-purpose'),
          label: 'What’s this group for?',
          style: PickerStyle.radio,
          value: purpose,
          helper: 'Admins can change its tools later in Manage Group.',
          options: [
            for (final p in GroupPurpose.values)
              PickerOption(value: p, label: p.label, description: p.line),
          ],
          onChanged: lost ? null : (p) => setState(() => purpose = p),
        ),
      ],
    ),
  );
}

/// Opens Join with a code. Returns the group's id. [code] comes from an
/// invite link (16.6): it's filled in, and Continue looks it up.
Future<String?> showJoinGroup(
  BuildContext context,
  SharedHub hub, {
  String? code,
}) async {
  final form = GlobalKey<_JoinGroupState>();
  return showAdaptiveModal<String>(
    context,
    title: 'Join with a code',
    purpose: ModalPurpose.choice,
    body: _JoinGroup(key: form, hub: hub, initial: code),
    primary: ModalAction(
      'Continue',
      onPressed: () async {
        final state = form.currentState;
        return state != null && await state.review(context);
      },
    ),
  );
}

class _JoinGroup extends StatefulWidget {
  const _JoinGroup({super.key, required this.hub, this.initial});
  final SharedHub hub;
  final String? initial;
  @override
  State<_JoinGroup> createState() => _JoinGroupState();
}

class _JoinGroupState extends State<_JoinGroup> {
  var command = newLocalId();
  late final participant = newLocalId();
  late final code = TextEditingController(
    text: widget.initial == null ? null : spacedJoinCode(widget.initial!),
  );
  late final display = TextEditingController(
    text: widget.hub.source().profileName,
  );
  String? codeError, displayError, problem;
  bool lost = false;

  /// The group the lost answer was about. Its code may be used up by now, so
  /// the same command goes again instead of a new review.
  SharedGroup? joining;

  @override
  void dispose() {
    code.dispose();
    display.dispose();
    super.dispose();
  }

  Future<void> join(SharedGroup g, String token, String name) async {
    joining = g;
    await widget.hub.source().writer.submit(
      g.id,
      'accept',
      {
        'token': token,
        'consent': true,
        'display': name,
        'participant': participant,
      },
      version: g.version,
      id: command,
    );
    widget.hub.choose(g.id);
  }

  /// Joining with a 7-character invite code (16.6, R18): it's looked up, the
  /// group's name and what joining shares are shown, and it joins at once if
  /// the user agrees. The code's lost answer goes again with the same id.
  bool codeLost = false;
  Future<bool> joinByCode(BuildContext context, String short, String name) async {
    final writer = widget.hub.source().writer;
    Future<bool> send() async {
      final r = await writer.joinWithCode(
        id: command,
        code: short,
        display: name,
        participant: participant,
      );
      if (r['group_id'] case final String g) widget.hub.choose(g);
      return true;
    }

    if (codeLost) return send();
    final found = CodeLookup(short, await writer.lookUpCode(short));
    if (!context.mounted) return false;
    if (found.member) reject('Already an active member');
    final ends = found.ends;
    final agreed = await showAdaptiveModal<bool>(
      context,
      title: found.place == null
          ? 'Join ${found.name}?'
          : 'Join ${found.name} as ${found.place}?',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(found.disclosure),
          const SizedBox(height: Space.md),
          FactRow('People', '${found.people}'),
          if (found.by != null) FactRow('Code from', found.by!),
          if (ends != null)
            FactRow('Code ends', civilDay(civilDayOf(ends.toIso8601String())!)),
          // A code for one person (16.6 review): the place keeps its name.
          if (found.place != null)
            FactRow('You’ll be', found.place!)
          else
            FactRow('You’ll join as', name),
        ],
      ),
      primary: const ModalAction('Join group', value: true),
    );
    if (agreed != true) return false;
    codeLost = true;
    return send();
  }

  /// Asks the server about the code, shows what joining shares, and joins
  /// only if the user agrees. Cancelling there isn't a problem to report.
  Future<bool> review(BuildContext context) async {
    final source = widget.hub.source();
    final text = code.text.trim(), name = display.text.trim();
    final short = normalJoinCode(text);
    setState(() {
      codeError = text.isEmpty
          ? 'Enter the invite code.'
          : short == null && text.split('.').length != 2
          ? 'Check the code. It’s 7 letters and numbers.'
          : null;
      displayError = name.isEmpty ? 'Enter the name others will see.' : null;
      problem = null;
    });
    if (codeError != null || name.isEmpty) return false;
    if (short != null) {
      try {
        final joined = await joinByCode(context, short, name);
        if (!joined) codeLost = false;
        return joined;
      } on LocalRuleException catch (e) {
        setState(() {
          problem = sharedReason(e.message);
          command = newLocalId();
          codeLost = false;
          lost = false;
        });
      } catch (_) {
        // After Join group the join may have gone through: the same id asks
        // again. Before it, nothing happened.
        setState(() {
          if (codeLost) {
            lost = true;
          } else {
            problem =
                'Couldn’t reach Salapiya’s server. Check the connection and try again.';
          }
        });
      }
      return false;
    }
    try {
      final retrying = lost ? joining : null;
      if (retrying != null) {
        await join(retrying, text.split('.')[1], name);
        return true;
      }
      final review = await source.writer.reviewInvitation(text);
      final g = SharedGroup(object(review['document']));
      if (!context.mounted) return false;
      final claim = review['claim'] as String?;
      final agreed = await showAdaptiveModal<bool>(
        context,
        title: 'Join ${g.name}?',
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(review['disclosure'] as String),
            const SizedBox(height: Space.md),
            FactRow('People', '${g.people.length}'),
            FactRow('Bills', '${g.bills.length}'),
            if (claim != null)
              FactRow(
                'You’ll be',
                '${g.personName(claim)}. Earlier payments an admin confirmed for them stay marked that way.',
              ),
          ],
        ),
        primary: const ModalAction('Join group', value: true),
      );
      if (agreed != true) return false;
      await join(g, text.split('.')[1], name);
      return true;
    } on LocalRuleException catch (e) {
      setState(() {
        problem = sharedReason(e.message);
        command = newLocalId();
        joining = null;
        lost = false;
      });
    } catch (_) {
      setState(() => lost = true);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => CompactForm(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (lost) ...[
          const InlineNotice(
            lostResponseMessage,
            title: lostResponseTitle,
            tone: NoticeTone.warning,
            live: true,
          ),
          SizedBox(height: CompactForm.fieldGap(context)),
        ],
        if (problem != null) ...[
          InlineNotice(problem!, tone: NoticeTone.error, live: true),
          SizedBox(height: CompactForm.fieldGap(context)),
        ],
        HelpTextField(
          key: const ValueKey('group-code'),
          label: 'Invite code',
          controller: code,
          required: true,
          readOnly: lost,
          hintText: 'Example: K7M 2QXP',
          helper:
              'The 7 letters and numbers an admin shared, or the whole code from an email invitation.',
          errorText: codeError,
        ),
        SizedBox(height: CompactForm.fieldGap(context)),
        HelpTextField(
          helper: 'How the others will see you here.',
          key: const ValueKey('group-display'),
          label: 'Your name in this group',
          controller: display,
          required: true,
          readOnly: lost,
          errorText: displayError,
        ),
      ],
    ),
  );
}
