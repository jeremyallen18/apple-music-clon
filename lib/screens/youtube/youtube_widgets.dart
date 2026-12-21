import 'package:flutter/material.dart';

import '../../models/music_artist.dart';
import '../../models/music_playlist.dart';
import '../../models/music_track.dart';
import '../../models/thumbnails.dart';
import '../../models/youtube_user.dart';
import '../../services/app_services.dart';
import '../../services/youtube_music/library_sync_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/theme_colors.dart';
import '../../widgets/app_settings_sheet.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/media_card.dart';
import '../../widgets/music/net_artwork.dart';
import '../../widgets/song_actions.dart';
import '../home_shell.dart';
import 'channel_screen.dart';
import 'now_playing_screen.dart';
import 'youtube_playlist_screen.dart';

// ---------- Navegación ----------

void openPlaylist(BuildContext context, MusicPlaylist playlist) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => YouTubePlaylistScreen(playlist: playlist)));

void openChannel(BuildContext context, MusicArtist artist) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChannelScreen(artist: artist)));

// ---------- Tarjetas ----------

/// Portada de una lista con su nombre debajo.
class PlaylistCard extends StatelessWidget {
  const PlaylistCard({super.key, required this.playlist, required this.size});

  final MusicPlaylist playlist;
  final double size;

  @override
  Widget build(BuildContext context) {
    return MediaCard(
      width: size,
      cover: NetArtwork(thumbnails: playlist.thumbnails, size: size, icon: Icons.queue_music_rounded),
      title: playlist.title,
      subtitle: playlistSubtitle(playlist),
      onTap: () => openPlaylist(context, playlist),
    );
  }
}

/// Foto redonda de un canal con su nombre.
class ArtistCircle extends StatelessWidget {
  const ArtistCircle({super.key, required this.artist, required this.size});

  final MusicArtist artist;
  final double size;

  @override
  Widget build(BuildContext context) {
    return MediaCard(
      width: size,
      centered: true,
      cover: NetArtwork(thumbnails: artist.thumbnails, size: size, circle: true, icon: Icons.person_rounded),
      title: artist.name,
      onTap: () => openChannel(context, artist),
    );
  }
}

/// Portada de una canción: al tocarla reproduce [tracks] desde [index].
class TrackCard extends StatelessWidget {
  const TrackCard({super.key, required this.tracks, required this.index, required this.size, this.contextTitle});

  final List<MusicTrack> tracks;
  final int index;
  final double size;
  final String? contextTitle;

  @override
  Widget build(BuildContext context) {
    final track = tracks[index];
    return MediaCard(
      width: size,
      cover: NetArtwork(thumbnails: track.thumbnails, size: size),
      title: track.title,
      subtitle: track.artistLabel,
      onTap: () => NowPlayingScreen.play(context, tracks, index, contextTitle: contextTitle),
    );
  }
}

String? playlistSubtitle(MusicPlaylist p) {
  final count = p.trackCount;
  return switch (p.kind) {
    PlaylistKind.liked => 'Tus "Me gusta"',
    PlaylistKind.external => p.owner,
    PlaylistKind.owned => count == null ? null : (count == 1 ? '1 video' : '$count videos'),
  };
}

/// "1,2 M de suscriptores".
String subscribersLabel(int count) {
  String fmt(double v) => v.toStringAsFixed(v < 10 ? 1 : 0).replaceAll('.0', '').replaceAll('.', ',');
  final text = count >= 1000000
      ? '${fmt(count / 1000000)} M'
      : count >= 1000
          ? '${fmt(count / 1000)} k'
          : '$count';
  return count == 1 ? '1 suscriptor' : '$text de suscriptores';
}

// ---------- Cuenta y sincronización ----------

/// Foto de la cuenta de Google (o la inicial). Abre la hoja de la cuenta.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.user});

  final YouTubeUser? user;

  @override
  Widget build(BuildContext context) {
    final name = user?.displayName ?? user?.email ?? '';
    final initial = name.isEmpty ? null : name.characters.first.toUpperCase();
    final photo = user?.photoUrl;
    return IconButton(
      tooltip: 'Cuenta y configuración',
      onPressed: () => showAccountSheet(context),
      padding: EdgeInsets.zero,
      icon: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        clipBehavior: Clip.antiAlias,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xff8e8e93)),
        child: photo != null
            ? NetArtwork(thumbnails: Thumbnails(small: photo, medium: photo, large: photo), size: 36, circle: true)
            : initial == null
                ? const Icon(Icons.person_rounded, color: Colors.white, size: 22)
                : Text(initial, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// Hoja con la cuenta: sincronizar, música del dispositivo, ajustes y salir.
Future<void> showAccountSheet(BuildContext context) {
  final user = auth.user;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  return showAppSheet<void>(
    context,
    builder: (sheet) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        SheetHeader(
          title: user?.displayName ?? 'Tu cuenta',
          subtitle: user?.email,
          leading: AccountAvatar(user: user),
        ),
        SheetAction(
          icon: Icons.sync_rounded,
          label: 'Sincronizar biblioteca',
          onTap: () {
            Navigator.of(sheet).pop();
            syncWithFeedback(messenger);
          },
        ),
        SheetAction(
          icon: Icons.phone_android_rounded,
          label: 'Música del dispositivo',
          onTap: () {
            Navigator.of(sheet).pop();
            navigator.push(HomeShell.route());
          },
        ),
        SheetAction(
          icon: Icons.settings_outlined,
          label: 'Configuración',
          onTap: () {
            Navigator.of(sheet).pop();
            showAppSettings(context);
          },
        ),
        const SheetDivider(),
        SheetAction(
          icon: Icons.logout_rounded,
          label: 'Cerrar sesión',
          onTap: () {
            Navigator.of(sheet).pop();
            auth.signOut();
          },
        ),
        SheetAction(
          icon: Icons.person_remove_outlined,
          label: 'Quitar cuenta y borrar datos guardados',
          destructive: true,
          onTap: () async {
            Navigator.of(sheet).pop();
            if (await _confirmRemove(context)) await auth.removeAccount();
          },
        ),
      ],
    ),
  );
}

Future<bool> _confirmRemove(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('¿Quitar la cuenta?'),
      content: const Text(
        'Se cerrará la sesión, se revocará el permiso de la app sobre tu cuenta de YouTube '
        'y se borrará la biblioteca guardada en este teléfono. Tu cuenta de YouTube no cambia.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancelar')),
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text('Quitar', style: TextStyle(color: Theme.of(dialog).colorScheme.error)),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Sincroniza y avisa cómo salió.
Future<void> syncWithFeedback(ScaffoldMessengerState messenger) async {
  final outcome = await youtubeLibrary.sync();
  final text = switch (outcome) {
    SyncOutcome.updated => 'Tu biblioteca está actualizada.',
    SyncOutcome.partial ||
    SyncOutcome.failed =>
      youtubeLibrary.syncError?.message ?? 'No se pudo sincronizar la biblioteca.',
  };
  showToast(messenger, text);
}

/// "Última sincronización: hoy, 10:42", o un aviso si nunca se completó.
class SyncStatusLine extends StatelessWidget {
  const SyncStatusLine({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([youtubeLibrary, auth]),
      builder: (context, _) {
        final last = youtubeLibrary.library.lastSyncedAt;
        final String text;
        if (youtubeLibrary.syncing) {
          text = 'Sincronizando biblioteca…';
        } else if (auth.offline) {
          text = 'Sin conexión: se muestran los datos guardados${last == null ? '' : ' (${syncDateLabel(last)})'}.';
        } else if (last == null) {
          text = 'La biblioteca todavía no se sincronizó.';
        } else {
          text = 'Última sincronización: ${syncDateLabel(last)}';
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Row(
            children: [
              if (youtubeLibrary.syncing)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 1.6)),
                ),
              Expanded(child: Text(text, style: AppText.footnote.copyWith(color: context.textMuted))),
            ],
          ),
        );
      },
    );
  }
}

const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// "hoy, 10:42", "ayer, 08:05" o "3 de diciembre, 21:30".
String syncDateLabel(DateTime date, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final time = '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  final day = DateTime(date.year, date.month, date.day);
  final diff = DateTime(today.year, today.month, today.day).difference(day).inDays;
  if (diff == 0) return 'hoy, $time';
  if (diff == 1) return 'ayer, $time';
  final year = date.year == today.year ? '' : ' de ${date.year}';
  return '${date.day} de ${_months[date.month - 1]}$year, $time';
}
