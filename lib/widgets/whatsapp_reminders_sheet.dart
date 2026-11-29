import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:proyecto_entrega1/models/trip.dart';
import 'package:proyecto_entrega1/services/trips_service.dart';
import 'package:proyecto_entrega1/services/whatsapp_service.dart';
import 'package:proyecto_entrega1/utils/balance.dart';
import 'package:proyecto_entrega1/utils/snackbar_utils.dart';

// hoja inferior para mandar a cada deudor por whatsapp lo que debe
Future<void> showWhatsAppRemindersSheet({
  required BuildContext context,
  required Trip trip,
  required TripBalances balances,
  required Future<Map<String, String>> phones,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _WhatsAppRemindersSheet(
      trip: trip,
      balances: balances,
      phones: phones,
    ),
  );
}

class _WhatsAppRemindersSheet extends StatefulWidget {
  const _WhatsAppRemindersSheet({
    required this.trip,
    required this.balances,
    required this.phones,
  });

  final Trip trip;
  final TripBalances balances;
  final Future<Map<String, String>> phones;

  @override
  State<_WhatsAppRemindersSheet> createState() =>
      _WhatsAppRemindersSheetState();
}

class _WhatsAppRemindersSheetState extends State<_WhatsAppRemindersSheet> {
  // deudores a los que ya se les abrio el chat
  final Set<String> _sent = {};
  String? _sending;

  String _money(double v) =>
      '\$${v.toStringAsFixed(2)} ${widget.trip.currency}';

  Future<void> _send(String debtorId, String phone, String message) async {
    setState(() => _sending = debtorId);

    final ok = await WhatsAppService.send(phone: phone, message: message);

    if (!mounted) return;
    setState(() {
      _sending = null;
      if (ok) _sent.add(debtorId);
    });

    if (!ok) showSnackbarMessage(context, 'No se pudo abrir WhatsApp.');
  }

  Future<void> _preview(
    String debtorId,
    String name,
    String? phone,
    String message,
  ) async {
    final send = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Mensaje para $name'),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cerrar'),
          ),
          if (phone != null)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: WhatsAppService.brandColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context, true),
              icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 18),
              label: const Text('Enviar'),
            ),
        ],
      ),
    );

    if (send == true && phone != null && mounted) {
      await _send(debtorId, phone, message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final me = TripsService.uid;

    // el usuario actual no se manda recordatorio a si mismo
    final debts = WhatsAppService.debtsByDebtor(widget.balances)..remove(me);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: FutureBuilder<Map<String, String>>(
          future: widget.phones,
          builder: (context, snapshot) {
            final loading = snapshot.connectionState != ConnectionState.done;
            final phones = snapshot.data ?? const <String, String>{};

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const FaIcon(
                      FontAwesomeIcons.whatsapp,
                      color: WhatsAppService.brandColor,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Cobrar por WhatsApp',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Envía a cada persona un mensaje con lo que debe en '
                  '"${widget.trip.title}". Toca un nombre para ver el mensaje.',
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 12),

                if (loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (debts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text('Nadie tiene pagos pendientes 🎉'),
                  )
                else ...[
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: debts.entries.map((entry) {
                        final debtorId = entry.key;
                        final name = widget.balances.nameOf(debtorId);
                        final phone = phones[debtorId];
                        final total = entry.value.fold<double>(
                          0,
                          (sum, t) => sum + t.amount,
                        );
                        final message = WhatsAppService.buildMessage(
                          trip: widget.trip,
                          balances: widget.balances,
                          debtorId: debtorId,
                          debts: entry.value,
                          myId: me,
                        );
                        final sent = _sent.contains(debtorId);

                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          onTap: () =>
                              _preview(debtorId, name, phone, message),
                          leading: CircleAvatar(
                            backgroundColor: sent
                                ? WhatsAppService.brandColor.withValues(
                                    alpha: 0.15,
                                  )
                                : cs.surfaceContainerHighest,
                            foregroundColor: sent
                                ? WhatsAppService.brandColor
                                : cs.onSurfaceVariant,
                            child: sent
                                ? const Icon(Icons.check)
                                : Text(
                                    name.isNotEmpty
                                        ? name[0].toUpperCase()
                                        : '?',
                                  ),
                          ),
                          title: Text(
                            name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            phone == null
                                ? 'Sin número registrado'
                                : 'Debe ${_money(total)}',
                            style: TextStyle(
                              color: phone == null
                                  ? cs.error
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          trailing: phone == null
                              ? null
                              : _sending == debtorId
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor:
                                        WhatsAppService.brandColor,
                                  ),
                                  onPressed: _sending != null
                                      ? null
                                      : () =>
                                            _send(debtorId, phone, message),
                                  icon: const FaIcon(
                                    FontAwesomeIcons.whatsapp,
                                    size: 18,
                                  ),
                                  label: Text(sent ? 'Reenviar' : 'Enviar'),
                                ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: _sent.length / debts.length,
                    color: WhatsAppService.brandColor,
                    backgroundColor: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_sent.length} de ${debts.length} enviados',
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
