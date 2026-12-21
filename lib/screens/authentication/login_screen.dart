import 'package:flutter/material.dart';

import '../../services/app_error.dart';
import '../../services/authentication/auth_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/theme_colors.dart';
import '../home_shell.dart';

/// Conectar la cuenta de Google. La contraseña la pide Google en su propia
/// pantalla; la app nunca la ve.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, required this.auth});

  final AuthService auth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: auth,
        builder: (context, _) {
          final busy = auth.status == AuthStatus.signingIn || auth.status == AuthStatus.starting;
          final error = auth.error;
          return SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(color: kAccent, borderRadius: BorderRadius.circular(24)),
                        child: const Icon(Icons.music_note_rounded, size: 54, color: Colors.white),
                      ),
                      const SizedBox(height: 28),
                      Semantics(
                        header: true,
                        child:
                            const Text('Tu música, a tu manera.', textAlign: TextAlign.center, style: AppText.title1),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Conecta tu cuenta de Google para acceder a tu biblioteca de YouTube Music.',
                        textAlign: TextAlign.center,
                        style: AppText.callout.copyWith(color: context.textSecondary),
                      ),
                      const SizedBox(height: 32),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          onPressed: busy ? null : auth.signIn,
                          child: busy
                              ? const SizedBox.square(
                                  dimension: 22,
                                  child: CircularProgressIndicator(strokeWidth: 2.5, semanticsLabel: 'Conectando'),
                                )
                              : const Text('Continuar con Google', style: TextStyle(fontSize: 16)),
                        ),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 16),
                        _ErrorText(error: error),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Al continuar, autorizas el acceso a los datos que la integración necesita.',
                        textAlign: TextAlign.center,
                        style: AppText.footnote.copyWith(color: context.textMuted),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Solo lectura: tus listas, tus "Me gusta" y tus suscripciones de YouTube.',
                        textAlign: TextAlign.center,
                        style: AppText.footnote.copyWith(color: context.textFaint),
                      ),
                      const SizedBox(height: 28),
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push(HomeShell.route()),
                        icon: const Icon(Icons.phone_android_rounded),
                        label: const Text('Usar la música del dispositivo'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText({required this.error});

  final AppError error;

  @override
  Widget build(BuildContext context) {
    final color = error.kind == AppErrorKind.signInCancelled ? context.textMuted : Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Text(error.message, textAlign: TextAlign.center, style: AppText.subhead.copyWith(color: color)),
    );
  }
}
