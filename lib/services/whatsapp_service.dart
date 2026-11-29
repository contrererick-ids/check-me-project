import 'dart:ui' show Color;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:proyecto_entrega1/models/group_member.dart';
import 'package:proyecto_entrega1/models/trip.dart';

// envia por whatsapp a cada persona lo que debe en una actividad
class WhatsAppService {
  WhatsAppService._();

  static const Color brandColor = Color(0xFF25D366);

  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  // convierte un telefono al formato que pide wa.me (solo digitos, con lada de pais).
  // regresa null si el numero no es valido.
  static String? toWhatsAppNumber(String? phone) {
    if (phone == null) return null;

    var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');

    // prefijo internacional 00 (ej. 0052...)
    if (digits.startsWith('00')) digits = digits.substring(2);

    // formato anterior de mexico +52 1 XX XXXX XXXX
    if (digits.length == 13 && digits.startsWith('521')) {
      digits = '52${digits.substring(3)}';
    }

    // numero nacional de 10 digitos: se asume mexico
    if (digits.length == 10) digits = '52$digits';

    if (digits.length < 11 || digits.length > 15) return null;
    return digits;
  }

  // telefonos de los participantes de la actividad (id del miembro -> numero para wa.me)
  static Future<Map<String, String>> phonesForTrip(Trip trip) async {
    final phones = <String, String>{};

    // 1. telefonos guardados en el grupo (incluye contactos sin cuenta)
    final groupId = trip.groupId;
    if (groupId != null) {
      try {
        final doc = await _db.collection('groups').doc(groupId).get();
        final members = (doc.data()?['members'] as List<dynamic>?) ?? const [];

        for (final raw in members) {
          final member = GroupMember.fromMap(
            Map<String, dynamic>.from(raw as Map),
          );
          final number = toWhatsAppNumber(member.phone);
          if (number == null) continue;

          phones[member.id] = number;
          if (member.userId != null) {
            phones.putIfAbsent(member.userId!, () => number);
          }
        }
      } catch (_) {
        // sin conexion o sin permiso: seguimos con lo que haya
      }
    }

    // 2. usuarios registrados sin telefono en el grupo: se busca en su perfil
    final missing = trip.userIds.where(
      (id) =>
          !phones.containsKey(id) &&
          !id.startsWith('contact_') &&
          !id.startsWith('legacy_'),
    );

    await Future.wait(
      missing.map((uid) async {
        try {
          final doc = await _db.collection('usuarios').doc(uid).get();
          final number = toWhatsAppNumber(doc.data()?['celular'] as String?);
          if (number != null) phones[uid] = number;
        } catch (_) {}
      }),
    );

    return phones;
  }
}
