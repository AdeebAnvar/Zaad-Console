import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'console_edit_cubit.dart';
import 'console_session_cubit.dart';

class ConsoleIdentityBar extends StatelessWidget {
  const ConsoleIdentityBar({super.key});

  @override
  Widget build(BuildContext context) {
    final identity = context.watch<ConsoleSessionCubit>().state.identity;
    final edit = context.watch<ConsoleEditCubit>().state;
    final scheme = Theme.of(context).colorScheme;
    if (identity == null) return const SizedBox.shrink();

    return Material(
      color: scheme.surface,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45))),
        ),
        child: Row(
          children: [
            _Logo(path: identity.logoPath, url: identity.logoUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    identity.branchName ?? 'Branch ${identity.branchId ?? '—'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  Text(
                    [
                      if (identity.sessionUserName != null) identity.sessionUserName,
                      if (identity.sessionRole != null) identity.sessionRole,
                      '${identity.users.length} branch user${identity.users.length == 1 ? '' : 's'}',
                    ].whereType<String>().join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (context.read<ConsoleEditCubit>().canOfferUnlock)
              edit.unlocked
                  ? FilledButton.tonalIcon(
                      onPressed: () => context.read<ConsoleEditCubit>().lock(),
                      icon: const Icon(Icons.lock_open, size: 16),
                      label: Text('Editing as ${edit.username ?? 'support'}'),
                    )
                  : OutlinedButton.icon(
                      onPressed: edit.busy ? null : () => _unlock(context),
                      icon: const Icon(Icons.lock_outline, size: 16),
                      label: const Text('Unlock edit'),
                    ),
          ],
        ),
      ),
    );
  }

  Future<void> _unlock(BuildContext context) async {
    final user = TextEditingController();
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Support edit login'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: user,
              decoration: const InputDecoration(labelText: 'Username'),
            ),
            TextField(
              controller: pass,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Unlock')),
        ],
      ),
    );
    if (ok != true || !context.mounted) {
      user.dispose();
      pass.dispose();
      return;
    }
    final success = await context.read<ConsoleEditCubit>().unlock(
          username: user.text,
          password: pass.text,
        );
    user.dispose();
    pass.dispose();
    if (!success && context.mounted) {
      final error = context.read<ConsoleEditCubit>().state.error ?? 'Unlock failed';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }
}

class _Logo extends StatelessWidget {
  const _Logo({this.path, this.url});

  final String? path;
  final String? url;

  @override
  Widget build(BuildContext context) {
    Widget fallback() => CircleAvatar(
          radius: 18,
          child: Icon(Icons.storefront, size: 18, color: Theme.of(context).colorScheme.primary),
        );

    if (path != null && File(path!).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(File(path!), width: 36, height: 36, fit: BoxFit.cover),
      );
    }
    if (url != null && url!.startsWith('http')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          url!,
          width: 36,
          height: 36,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
        ),
      );
    }
    return fallback();
  }
}
