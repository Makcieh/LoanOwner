import 'package:flutter/material.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import 'tactile_components.dart';

/// A loan can belong to a person other than the signed-in account holder.
class LoanOwnerField extends StatelessWidget {
  const LoanOwnerField({
    super.key,
    required this.controller,
    required this.ownerId,
    required this.onSelected,
    this.shared = false,
    this.editing = false,
    this.enabled = true,
  });

  final LoanOwnerController controller;
  final String? ownerId;
  final ValueChanged<String> onSelected;
  final bool shared;
  final bool editing;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final owner = controller.caretakers.where((c) => c.id == ownerId).firstOrNull;
    final label = shared
        ? 'Shared ownership'
        : owner == null || owner.isSelf
        ? 'You'
        : owner.name;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      leading: owner == null || shared
          ? const Icon(Icons.people_outline)
          : OwnerAvatarBubble(initials: owner.initials, tone: owner.colorTone, size: 34),
      title: const Text('Loan owner'),
      subtitle: Text(label),
      trailing: const Icon(Icons.expand_more),
      enabled: enabled,
      onTap: () async {
        final id = await showDialog<String>(
          context: context,
          builder: (_) => _ChooseLoanOwner(
            controller: controller,
            initialId: shared ? null : ownerId,
            shared: shared,
            editing: editing,
          ),
        );
        if (context.mounted && id != null && (shared || id != ownerId)) onSelected(id);
      },
    );
  }
}

class _ChooseLoanOwner extends StatefulWidget {
  const _ChooseLoanOwner({
    required this.controller,
    required this.initialId,
    required this.shared,
    required this.editing,
  });
  final LoanOwnerController controller;
  final String? initialId;
  final bool shared;
  final bool editing;

  @override
  State<_ChooseLoanOwner> createState() => _ChooseLoanOwnerState();
}

class _ChooseLoanOwnerState extends State<_ChooseLoanOwner> {
  final _name = TextEditingController();
  late String? _selected = widget.initialId;
  bool _adding = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_saving) return;
    if (!_adding) {
      Navigator.pop(context, _selected);
      return;
    }
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Enter at least two characters.');
      return;
    }
    setState(() => _saving = true);
    try {
      final person = await widget.controller.inviteCaretaker(name);
      if (mounted) Navigator.pop(context, person.id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e is ApiException ? e.message : 'Could not add this person. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Whose loan is this?'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.shared
                  ? 'Choosing one person replaces the split for this loan. Past payments keep their original payer.'
                  : 'Choose who owes the balance. The loan stays on your account and past payments keep their original payer.',
            ),
            const SizedBox(height: 12),
            for (final person in widget.controller.caretakers)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: OwnerAvatarBubble(initials: person.initials, tone: person.colorTone, size: 34),
                title: Text(person.isSelf ? 'You' : person.name),
                selected: !_adding && _selected == person.id,
                trailing: !_adding && _selected == person.id ? const Icon(Icons.check_circle) : null,
                onTap: _saving
                    ? null
                    : () => setState(() {
                        _adding = false;
                        _selected = person.id;
                      }),
              ),
            if (_adding)
              TextField(
                controller: _name,
                enabled: !_saving,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: 'Person’s name', errorText: _error),
                onSubmitted: (_) => _confirm(),
              )
            else
              TextButton.icon(
                onPressed: () => setState(() => _adding = true),
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Add a person'),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving || (!_adding && _selected == null) ? null : _confirm,
          child: Text(
            _saving
                ? 'Adding…'
                : widget.editing
                ? 'Save owner'
                : 'Select owner',
          ),
        ),
      ],
    );
  }
}
