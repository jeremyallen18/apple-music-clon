package com.example.musicplayer

import android.service.notification.NotificationListenerService

// Android solo deja ver y controlar la reproducción de otras apps (sus sesiones
// multimedia) a las apps con "acceso a notificaciones". Este servicio existe
// solo para eso: no lee ni guarda ninguna notificación.
class MediaListenerService : NotificationListenerService()
