import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:proyecto_entrega1/models/trip.dart';
import 'package:proyecto_entrega1/services/trips_service.dart';
import 'package:proyecto_entrega1/utils/balance.dart';
import 'package:proyecto_entrega1/utils/firestore_errors.dart';
import 'package:proyecto_entrega1/utils/snackbar_utils.dart';

// solo el creador puede terminar una actividad, y solo si sigue activa
bool canFinishTrip(Trip trip) =>
    !trip.isFinished && trip.ownerId == TripsService.uid;

// pide confirmacion y termina la actividad. si hay pagos pendientes se advierte.
// regresa true si la actividad se termino.
Future<bool> confirmFinishTrip(
  BuildContext context,
  Trip trip, {
  TripBalances? balances,
}) async {
  // si no nos pasan los balances se calculan; si fallan, se confirma sin el detalle
  TripBalances? current = balances;
  if (current == null) {
    try {
      current = await TripsService.fetchBalances(trip);
    } catch (_) {}
  }
  if (!context.mounted) return false;

  final pending = current?.transfers ?? const <Transfer>[];
  final pendingTotal = pending.fold<double>(0, (sum, t) => sum + t.amount);

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      final cs = Theme.of(context).colorScheme;

      return AlertDialog(
        title: const Text('Terminar actividad'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '"${trip.title}" dejará de mostrarse en Home. Podrás seguir '
              'consultándola en Mis Gastos y Reportes.\n\n'
              'Esta acción no se puede deshacer.',
            ),
            if (pending.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        color: cs.onErrorContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        pending.length == 1
                            ? 'Aún hay 1 pago pendiente por '
                                '\$${pendingTotal.toStringAsFixed(2)} ${trip.currency}.'
                            : 'Aún hay ${pending.length} pagos pendientes por '
                                '\$${pendingTotal.toStringAsFixed(2)} ${trip.currency}.',
                        style: TextStyle(color: cs.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              pending.isEmpty ? 'Terminar' : 'Terminar de todos modos',
            ),
          ),
        ],
      );
    },
  );

  if (confirmed != true || !context.mounted) return false;

  try {
    final synced = await TripsService.finishTrip(trip);
    if (!context.mounted) return true;

    showSnackbarMessage(
      context,
      synced
          ? 'Actividad terminada.'
          : 'Sin conexión: la actividad se terminará cuando vuelva el internet.',
    );
    return true;
  } catch (e) {
    if (context.mounted) {
      showSnackbarMessage(context, firestoreErrorMessage(e));
    }
    return false;
  }
}

// etiqueta "Terminada" para las actividades que ya se terminaron
class FinishedBadge extends StatelessWidget {
  const FinishedBadge({super.key, required this.trip, this.showDate = false});

  final Trip trip;

  // muestra "Terminada el 30 de noviembre" en lugar de solo "Terminada"
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final date = trip.finishedAt;

    final text = showDate && date != null
        ? 'Terminada el ${DateFormat("d 'de' MMMM", "es").format(date)}'
        : 'Terminada';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_outline, size: 14, color: cs.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
