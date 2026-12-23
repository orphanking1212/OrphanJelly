import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/account_api.dart';
import '../../core/api/jellyfin_api.dart';
import '../../core/providers/account_providers.dart';

/// A form dialog that stays open and shows the reason when saving fails.
/// Completes with true once [onSubmit] succeeded.
class AccountDialog extends StatefulWidget {
  final String title;
  final String? intro;
  final String action;
  final List<Widget> Function(VoidCallback submit) fields;

  /// Returns a problem to show, or null when everything worked.
  final Future<String?> Function() onSubmit;

  const AccountDialog({
    super.key,
    required this.title,
    this.intro,
    required this.action,
    required this.fields,
    required this.onSubmit,
  });

  @override
  State<AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<AccountDialog> {
  bool _busy = false;
  String? _problem;

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    String? problem;
    try {
      problem = await widget.onSubmit();
    } catch (e) {
      problem = accountError(e);
    }
    if (!mounted) return;
    if (problem == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _problem = problem;
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.title),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.intro != null) ...[
                Text(widget.intro!),
                const SizedBox(height: 12),
              ],
              ...widget.fields(_submit),
              if (_problem != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _problem!,
                    key: const Key('dialog-problem'),
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('dialog-submit'),
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Working...' : widget.action),
          ),
        ],
      );
}

void _say(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

Future<void> changePasswordDialog(
    BuildContext context, WidgetRef ref, Session session) async {
  final current = TextEditingController();
  final next = TextEditingController();
  final again = TextEditingController();
  final api = ref.read(accountApiProvider);
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AccountDialog(
      title: 'Change password',
      intro: 'The server signs out your other devices when you do this.',
      action: 'Change',
      fields: (submit) => [
        TextField(
          key: const Key('password-current'),
          controller: current,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
              labelText: 'Current password',
              helperText: 'Leave empty if you have none'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('password-new'),
          controller: next,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'New password'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('password-again'),
          controller: again,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'New password again'),
          onSubmitted: (_) => submit(),
        ),
      ],
      onSubmit: () async {
        if (next.text.isEmpty) return 'Enter a new password.';
        if (next.text != again.text) return 'The new passwords differ.';
        await api.changePassword(session, current.text, next.text);
        return null;
      },
    ),
  );
  if (ok == true && context.mounted) _say(context, 'Password changed');
}

/// Returns whether a code was approved.
Future<bool> approveDeviceDialog(
  BuildContext context,
  WidgetRef ref,
  Session session, {
  String title = 'Sign in another device',
  String intro = 'Choose Quick Connect on your TV or other device and type the '
      'code it shows. Only do this for a device you have in front of you.',
  String done = 'The device is signed in',
}) async {
  final code = TextEditingController();
  final api = ref.read(accountApiProvider);
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AccountDialog(
      title: title,
      intro: intro,
      action: 'Approve',
      fields: (submit) => [
        TextField(
          key: const Key('quick-code'),
          controller: code,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Code'),
          onSubmitted: (_) => submit(),
        ),
      ],
      onSubmit: () async {
        final c = code.text.replaceAll(RegExp(r'\s'), '');
        if (c.isEmpty) return 'Enter the code.';
        await api.quickConnectApprove(session, c);
        return null;
      },
    ),
  );
  if (ok == true && context.mounted) _say(context, done);
  return ok == true;
}

/// A first password that is easy to read out. The person changes it later.
String temporaryPassword([Random? random]) {
  final r = random ?? Random.secure();
  const letters = 'abcdefghjkmnpqrstuvwxyz23456789';
  String part() =>
      List.generate(4, (_) => letters[r.nextInt(letters.length)]).join();
  return '${part()}-${part()}-${part()}';
}

/// For server owners: creates an account, from a pasted request or by hand.
Future<void> requestEmailDialog(
    BuildContext context, WidgetRef ref, Session session) async {
  final api = ref.read(accountApiProvider);
  final SignUpInfo info;
  try {
    info = await api.signUpInfo(session.baseUrl);
  } catch (e) {
    if (context.mounted) _say(context, accountError(e));
    return;
  }
  if (!context.mounted) return;
  final email = TextEditingController(text: info.email ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AccountDialog(
      title: 'Email for account requests',
      intro: 'People who ask for an account can then email you from the app. '
          'The address is added to your server\'s login message, so anyone who '
          'can open the server can read it. Leave it empty to remove it.',
      action: 'Save',
      fields: (submit) => [
        TextField(
          key: const Key('request-email'),
          controller: email,
          autofocus: true,
          autocorrect: false,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Your email address'),
          onSubmitted: (_) => submit(),
        ),
      ],
      onSubmit: () async {
        final address = email.text.trim();
        if (address.isNotEmpty && !SignUpInfo.isEmail(address)) {
          return 'That is not an email address.';
        }
        await api.setRequestEmail(session, address);
        return null;
      },
    ),
  );
  if (ok == true && context.mounted) {
    _say(context,
        email.text.trim().isEmpty ? 'Address removed.' : 'Address saved.');
  }
}

Future<void> addPersonDialog(
    BuildContext context, WidgetRef ref, Session session) async {
  final pasted = TextEditingController();
  final name = TextEditingController();
  final password = TextEditingController(text: temporaryPassword());
  final api = ref.read(accountApiProvider);
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => AccountDialog(
      title: 'Add a person',
      intro: 'Paste a request someone sent you, or just fill in a name. '
          'New people can watch every library until you limit them in the '
          'Jellyfin dashboard.',
      action: 'Create account',
      fields: (submit) => [
        TextField(
          key: const Key('person-request'),
          controller: pasted,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Request (optional)'),
          onChanged: (v) {
            final r = AccountRequest.parse(v);
            if (r != null) name.text = r.name;
          },
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('person-name'),
          controller: name,
          decoration: const InputDecoration(labelText: 'Username'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('person-password'),
          controller: password,
          decoration: const InputDecoration(
              labelText: 'First password',
              helperText: 'They can change it under Settings > Account'),
          onSubmitted: (_) => submit(),
        ),
      ],
      onSubmit: () async {
        if (name.text.trim().isEmpty) return 'Enter a username.';
        if (password.text.isEmpty) return 'Enter a first password.';
        await api.createUser(session, name.text.trim(), password.text);
        return null;
      },
    ),
  );
  if (ok != true || !context.mounted) return;
  final contact = AccountRequest.parse(pasted.text)?.contact ?? '';
  final reply = 'Your account is ready.\n'
      'Server: ${session.baseUrl}\n'
      'Username: ${name.text.trim()}\n'
      'First password: ${password.text}\n'
      'Please change the password after signing in.';
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: const Text('Account created'),
      content: SelectableText(reply),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: reply));
            Navigator.pop(c);
          },
          child: const Text('Copy for them'),
        ),
        if (SignUpInfo.isEmail(contact))
          TextButton(
            key: const Key('person-email'),
            onPressed: () async {
              var sent = false;
              try {
                sent = await launchUrl(
                    mailTo(contact, 'Your Jellyfin account is ready', reply));
              } catch (_) {}
              if (!sent && c.mounted) _say(c, 'No email app was found.');
            },
            child: const Text('Email them'),
          ),
        FilledButton(
            onPressed: () => Navigator.pop(c), child: const Text('Done')),
      ],
    ),
  );
}
