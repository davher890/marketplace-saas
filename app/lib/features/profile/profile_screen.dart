import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../repositories/profile_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/form_validation.dart';
import '../../widgets/marketing_consent.dart';
import '../../widgets/password_fields.dart';

/// "Mi perfil": personal details, promotional emails, password change,
/// password recovery and account deletion.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ContentWidth(
      maxWidth: 560,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Mi perfil'),
          AsyncView(
            value: ref.watch(profileProvider),
            onRetry: () => ref.invalidate(profileProvider),
            builder: (profile) => profile == null
                ? const SizedBox.shrink()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Keyed by id so the form resets if the account changes.
                      _DetailsCard(key: ValueKey(profile.id), profile: profile),
                      const SizedBox(height: 24),
                      _MarketingCard(
                        key: ValueKey('marketing-${profile.id}'),
                        profile: profile,
                      ),
                      const SizedBox(height: 24),
                      const _PasswordCard(),
                      const SizedBox(height: 24),
                      _RecoveryCard(email: profile.email),
                      const SizedBox(height: 24),
                      _DeleteAccountCard(isAdmin: profile.isAdmin),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _DetailsCard extends ConsumerStatefulWidget {
  const _DetailsCard({super.key, required this.profile});

  final Profile profile;

  @override
  ConsumerState<_DetailsCard> createState() => _DetailsCardState();
}

class _DetailsCardState extends ConsumerState<_DetailsCard> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.fullName);
  late final _phone = TextEditingController(text: widget.profile.phone);
  late DateTime? _birthDate = widget.profile.birthDate;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    // Enter in the last field gets here even with the button disabled.
    if (_saving) return;
    if (!validateForm(_formKey.currentState!)) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(profileRepositoryProvider)
          .updateProfile(
            fullName: _name.text.trim(),
            phone: _phone.text.trim(),
            birthDate: _birthDate,
          );
      ref.invalidate(profileProvider);
      if (mounted) showMessage(context, 'Datos guardados.');
    } catch (error) {
      if (mounted) showMessage(context, describeError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Datos personales',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              initialValue: widget.profile.email ?? '',
              enabled: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                helperText: 'El email no se puede modificar.',
                suffixIcon: Icon(Icons.lock_outline, color: AppColors.forest),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nombre'),
              autofillHints: const [AutofillHints.name],
              textInputAction: TextInputAction.next,
              maxLength: 120,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Escribe tu nombre' : null,
            ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _phone,
              decoration: const InputDecoration(
                labelText: 'Teléfono',
                hintText: '+34 600 000 000',
              ),
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              validator: validatePhone,
              onFieldSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 16),
            BirthDateField(
              initial: widget.profile.birthDate,
              onChanged: (date) => _birthDate = date,
            ),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerRight,
              child: SubmitButton(
                busy: _saving,
                onPressed: _save,
                label: 'Guardar',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Accepts or withdraws from the shop's promotional emails. Saved as soon as
/// the box is touched: leaving is as easy as joining.
class _MarketingCard extends ConsumerStatefulWidget {
  const _MarketingCard({super.key, required this.profile});

  final Profile profile;

  @override
  ConsumerState<_MarketingCard> createState() => _MarketingCardState();
}

class _MarketingCardState extends ConsumerState<_MarketingCard> {
  late bool _optIn = widget.profile.marketingOptIn;
  bool _saving = false;

  @override
  void didUpdateWidget(_MarketingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Changed somewhere else, e.g. with the link in an email.
    if (!_saving &&
        widget.profile.marketingOptIn != oldWidget.profile.marketingOptIn) {
      _optIn = widget.profile.marketingOptIn;
    }
  }

  Future<void> _save(bool optIn) async {
    final previous = _optIn;
    setState(() {
      _optIn = optIn;
      _saving = true;
    });
    try {
      final saved = await ref
          .read(profileRepositoryProvider)
          .updateMarketingOptIn(optIn);
      if (!mounted) return;
      ref.invalidate(profileProvider);
      // What the API says it stored, not what was asked for.
      setState(() {
        _optIn = saved.marketingOptIn;
        _saving = false;
      });
      showMessage(
        context,
        _optIn
            ? 'Recibirás nuestras novedades y ofertas por email.'
            : 'Ya no recibirás novedades ni ofertas por email.',
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _optIn = previous;
          _saving = false;
        });
        showMessage(context, describeError(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // The sentence tells what is stored: it waits for the API's answer.
    final receiving = _saving ? !_optIn : _optIn;
    return _Section(
      title: 'Novedades y ofertas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MarketingConsentField(value: _optIn, busy: _saving, onChanged: _save),
          const SizedBox(height: 12),
          Text(
            receiving
                ? 'Ahora las recibes en ${widget.profile.email ?? 'tu email'}. '
                      'Desmarca la casilla para dejar de recibirlas.'
                : 'Ahora no recibes novedades ni ofertas por email.',
          ),
        ],
      ),
    );
  }
}

class _PasswordCard extends ConsumerStatefulWidget {
  const _PasswordCard();

  @override
  ConsumerState<_PasswordCard> createState() => _PasswordCardState();
}

class _PasswordCardState extends ConsumerState<_PasswordCard> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Enter in the last field gets here even with the button disabled.
    if (_saving) return;
    if (!validateForm(_formKey.currentState!)) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(profileRepositoryProvider)
          .changePassword(
            currentPassword: _current.text,
            newPassword: _new.text,
          );
      _formKey.currentState!.reset();
      for (final c in [_current, _new, _confirm]) {
        c.clear();
      }
      if (mounted) showMessage(context, 'Contraseña cambiada.');
    } catch (error) {
      if (mounted) showMessage(context, describeError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Cambiar contraseña',
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PasswordField(
                controller: _current,
                label: 'Contraseña actual',
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.next,
                validator: (v) => (v == null || v.isEmpty)
                    ? 'Escribe tu contraseña actual'
                    : null,
              ),
              const SizedBox(height: 12),
              NewPasswordFields(
                password: _new,
                confirmation: _confirm,
                onSubmitted: _submit,
                differentFrom: _current,
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: SubmitButton(
                  busy: _saving,
                  onPressed: _submit,
                  label: 'Cambiar contraseña',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecoveryCard extends ConsumerStatefulWidget {
  const _RecoveryCard({required this.email});

  final String? email;

  @override
  ConsumerState<_RecoveryCard> createState() => _RecoveryCardState();
}

class _RecoveryCardState extends ConsumerState<_RecoveryCard> {
  bool _sending = false;

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(profileRepositoryProvider)
          .sendPasswordReset(widget.email!);
      if (mounted) {
        showMessage(
          context,
          'Te hemos enviado un email a ${widget.email} para elegir una nueva contraseña.',
        );
      }
    } catch (error) {
      if (mounted) showMessage(context, describeError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Recuperar contraseña',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '¿No recuerdas tu contraseña actual? Te enviaremos un enlace a '
            '${widget.email ?? 'tu email'} para elegir una nueva.',
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: SubmitButton(
              outlined: true,
              busy: _sending,
              onPressed: widget.email == null ? null : _send,
              label: 'Enviar enlace',
            ),
          ),
        ],
      ),
    );
  }
}

/// Google Play requires apps with sign up to let users delete their account.
class _DeleteAccountCard extends StatelessWidget {
  const _DeleteAccountCard({required this.isAdmin});

  final bool isAdmin;

  Future<void> _delete(BuildContext context) async {
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (deleted == true && context.mounted) {
      showMessage(context, 'Tu cuenta se ha eliminado.');
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _Section(
      title: 'Eliminar cuenta',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isAdmin
                ? 'Las cuentas de administrador no se pueden eliminar desde la '
                      'app. Primero hay que quitarle el rol de administrador.'
                : 'Se borrarán tu perfil, tu carrito y tus datos de acceso. '
                      'Los pedidos que hayas hecho se conservan, sin estar '
                      'ligados a ninguna cuenta, porque la tienda está obligada '
                      'a guardar sus ventas. Si alguna vez aceptaste recibir '
                      'novedades y ofertas por email, guardaremos la prueba de '
                      'ese permiso durante 3 años.',
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.error,
                side: BorderSide(color: colors.error),
              ),
              onPressed: isAdmin ? null : () => _delete(context),
              child: const Text('Eliminar mi cuenta'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks for the password again and deletes the account. Pops `true` when done.
class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog();

  @override
  ConsumerState<_DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _deleting = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_deleting) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await ref
          .read(profileRepositoryProvider)
          .deleteAccount(password: _password.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _error = describeError(error);
        });
        // Once the field has the error.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) validateForm(_formKey.currentState!);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('¿Eliminar tu cuenta?'),
      // With large text, the field and its error may not fit.
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Esta acción no se puede deshacer. Escribe tu contraseña para '
            'confirmarla.',
          ),
          const SizedBox(height: 16),
          Form(
            key: _formKey,
            child: PasswordField(
              controller: _password,
              label: 'Contraseña',
              autofocus: true,
              errorText: _error,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _password.text.isEmpty ? null : _delete(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _deleting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        SubmitButton(
          style: FilledButton.styleFrom(
            backgroundColor: colors.error,
            foregroundColor: colors.onError,
          ),
          busy: _deleting,
          onPressed: _password.text.isEmpty ? null : _delete,
          label: 'Eliminar',
        ),
      ],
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

/// Day, month and year of birth (optional), under a note on the birthday
/// treat. Three lists rather than a calendar: quicker for a date decades back.
/// Reports a date once all three are chosen, and null while any is missing.
class BirthDateField extends StatefulWidget {
  const BirthDateField({super.key, this.initial, required this.onChanged});

  final DateTime? initial;
  final ValueChanged<DateTime?> onChanged;

  @override
  State<BirthDateField> createState() => _BirthDateFieldState();
}

class _BirthDateFieldState extends State<BirthDateField> {
  late int? _day = widget.initial?.day;
  late int? _month = widget.initial?.month;
  late int? _year = widget.initial?.year;

  /// Bumped to rebuild the lists with new values (a form field only reads its
  /// initial value once): after clearing, and when the month gets shorter.
  int _generation = 0;

  /// Days in the chosen month (29 for February until a year is chosen).
  int get _daysInMonth =>
      _month == null ? 31 : DateUtils.getDaysInMonth(_year ?? 2000, _month!);

  void _update({int? day, int? month, int? year}) {
    setState(() {
      _day = day ?? _day;
      _month = month ?? _month;
      _year = year ?? _year;
      if (_day != null && _day! > _daysInMonth) {
        _day = _daysInMonth;
        _generation++;
      }
    });
    widget.onChanged(
      _day != null && _month != null && _year != null
          ? DateTime(_year!, _month!, _day!)
          : null,
    );
  }

  void _clear() {
    setState(() {
      _day = _month = _year = null;
      _generation++;
    });
    widget.onChanged(null);
  }

  String? _required(int? value) =>
      value == null && (_day != null || _month != null || _year != null)
      ? 'Falta'
      : null;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final thisYear = DateTime.now().year;
    final hasValue = _day != null || _month != null || _year != null;

    DropdownButtonFormField<int> list(
      String label,
      int? value,
      List<DropdownMenuItem<int>> items,
      void Function(int) onSelected,
    ) => DropdownButtonFormField<int>(
      key: ValueKey('$label-$_generation-${items.length}'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items,
      onChanged: (v) => v == null ? null : onSelected(v),
      validator: _required,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.mauve.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.mauve.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              const Icon(Icons.cake_outlined, color: AppColors.chocolate),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Dinos cuándo es tu cumpleaños y ese día tendrás '
                  'beneficios o descuentos especiales.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.chocolate,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: list('Día', _day, [
                for (var d = 1; d <= _daysInMonth; d++)
                  DropdownMenuItem(value: d, child: Text('$d')),
              ], (d) => _update(day: d)),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 4,
              child: list('Mes', _month, [
                for (var m = 1; m <= 12; m++)
                  DropdownMenuItem(value: m, child: Text(_months[m - 1])),
              ], (m) => _update(month: m)),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: list('Año', _year, [
                for (var y = thisYear; y >= 1900; y--)
                  DropdownMenuItem(value: y, child: Text('$y')),
              ], (y) => _update(year: y)),
            ),
          ],
        ),
        if (hasValue)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _clear,
              child: const Text('Quitar fecha de nacimiento'),
            ),
          ),
      ],
    );
  }
}
