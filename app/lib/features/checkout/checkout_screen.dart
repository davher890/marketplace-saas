import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../core/auth.dart';
import '../../core/theme.dart';
import '../../models/cart.dart';
import '../../models/coupon.dart';
import '../../models/order.dart';
import '../../models/shop_settings.dart';
import '../../repositories/cart_repository.dart';
import '../../repositories/catalog_repository.dart';
import '../../repositories/order_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/form_validation.dart';
import '../../widgets/marketing_consent.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: ref.read(currentUserProvider)?.fullName ?? '',
  );
  late final _email = TextEditingController(
    text: ref.read(currentUserProvider)?.email ?? '',
  );
  final _emailFocus = FocusNode();
  final _phone = TextEditingController();
  final _line1 = TextEditingController();
  final _line2 = TextEditingController();
  final _postalCode = TextEditingController();
  final _city = TextEditingController();
  final _province = TextEditingController();
  final _notes = TextEditingController();
  final _couponCode = TextEditingController();
  DeliveryMethod _delivery = DeliveryMethod.shipping;
  bool _submitting = false;

  /// The discount code the customer applied (checked by the API).
  Coupon? _coupon;
  bool _applyingCoupon = false;
  String? _couponError;

  /// Whether to ask about the shop's promotional emails: only to customers who
  /// haven't accepted them. Settled before the form shows and not changed
  /// after, so the question never pushes the fields away from a finger. Null
  /// while the profile loads.
  bool? _offerMarketing;
  String? _accountEmail;

  /// The answer to the marketing question; null until there is one.
  bool? _marketingOptIn;

  /// The emails go to the account's address: whether to say so, because the
  /// order has another one.
  bool _otherContactEmail = false;

  /// Loading the question can't hold up an order: past this time the form
  /// shows without it.
  static const _profileWait = Duration(seconds: 2);
  late final Timer _profileTimer;

  void _settleMarketingOffer(AsyncValue<Profile?> profile) {
    if (_offerMarketing != null) return;
    if (profile.hasError) {
      _offerMarketing = false;
    } else if (!profile.isLoading) {
      _offerMarketing = profile.value?.marketingOptIn == false;
      _accountEmail = profile.value?.email;
      _otherContactEmail = _hasOtherContactEmail;
    }
  }

  bool get _hasOtherContactEmail {
    final contact = _email.text.trim().toLowerCase();
    return _accountEmail != null &&
        contact.isNotEmpty &&
        contact != _accountEmail!.trim().toLowerCase();
  }

  void _updateContactNotice() {
    if (_otherContactEmail == _hasOtherContactEmail) return;
    setState(() => _otherContactEmail = _hasOtherContactEmail);
  }

  /// Not while typing, or the notice would come and go under the field. The
  /// browser may also fill the email in from another field, without focus.
  void _onEmailChanged() {
    if (!_emailFocus.hasFocus) _updateContactNotice();
  }

  bool get _pickup => _delivery == DeliveryMethod.pickup;

  @override
  void initState() {
    super.initState();
    // Madrid postal codes have their own rate: refresh the summary.
    _postalCode.addListener(() => setState(() {}));
    _email.addListener(_onEmailChanged);
    _emailFocus.addListener(_onEmailChanged);
    _profileTimer = Timer(_profileWait, () {
      if (_offerMarketing == null) setState(() => _offerMarketing = false);
    });
  }

  @override
  void dispose() {
    _profileTimer.cancel();
    _emailFocus.dispose();
    for (final c in [
      _name,
      _email,
      _phone,
      _line1,
      _line2,
      _postalCode,
      _city,
      _province,
      _notes,
      _couponCode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) =>
      (value == null || value.trim().isEmpty) ? _requiredError : null;

  String? _nullIfEmpty(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  int _shippingFor(Cart cart, ShopSettings? settings) =>
      settings?.shippingFor(
        cart.subtotalCents,
        pickup: _pickup,
        postalCode: _postalCode.text,
      ) ??
      0;

  /// What the applied coupon takes off this cart (0 without one, or when it
  /// gives nothing, like free shipping on a pickup order).
  int _discountFor(Cart cart, int shipping) =>
      _coupon?.discountFor(cart.subtotalCents, shipping) ?? 0;

  Future<void> _applyCoupon() async {
    // Enter in the field gets here even with the button disabled.
    if (_applyingCoupon) return;
    final code = _couponCode.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _applyingCoupon = true;
      _couponError = null;
    });
    try {
      final coupon = await ref.read(orderRepositoryProvider).applyCoupon(code);
      if (!mounted) return;
      setState(() {
        _coupon = coupon;
        _couponCode.clear();
      });
    } catch (error) {
      if (mounted) setState(() => _couponError = describeError(error));
    } finally {
      if (mounted) setState(() => _applyingCoupon = false);
    }
  }

  Future<void> _placeOrder() async {
    if (_submitting) return;
    _updateContactNotice();
    if (!validateForm(_formKey.currentState!)) return;
    final cart = ref.read(cartProvider).value;
    final discount = cart == null
        ? 0
        : _discountFor(
            cart,
            _shippingFor(cart, ref.read(shopSettingsProvider).value),
          );
    setState(() => _submitting = true);
    try {
      final order = await ref
          .read(orderRepositoryProvider)
          .checkout(
            CheckoutRequest(
              shippingName: _name.text.trim(),
              deliveryMethod: _delivery,
              contactEmail: _nullIfEmpty(_email),
              shippingPhone: _nullIfEmpty(_phone),
              customerNotes: _nullIfEmpty(_notes),
              // A coupon that gives nothing here isn't sent (the API would
              // refuse the order).
              couponCode: discount > 0 ? _coupon?.code : null,
              marketingOptIn: _marketingOptIn == true,
              shippingAddress: _pickup
                  ? null
                  : ShippingAddress(
                      line1: _line1.text.trim(),
                      line2: _line2.text.trim(),
                      postalCode: _postalCode.text.trim(),
                      city: _city.text.trim(),
                      province: _province.text.trim(),
                    ),
            ),
          );
      ref.invalidate(cartProvider);
      ref.invalidate(myOrdersProvider);
      if (_marketingOptIn == true) ref.invalidate(profileProvider);
      if (mounted) context.go('/orders/${order.id}?placed=1');
    } catch (error) {
      if (mounted) showMessage(context, describeError(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final settings = ref.watch(shopSettingsProvider).value;
    _settleMarketingOffer(ref.watch(profileProvider));

    Widget field(
      TextEditingController c,
      String label, {
      bool required = false,
      TextInputType? keyboard,
      List<String>? autofill,
      FocusNode? focusNode,
      int maxLines = 1,
    }) => Padding(
      // Keeps each field's error and focus with it when the address appears or
      // goes away.
      key: ValueKey(c),
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        focusNode: focusNode,
        decoration: InputDecoration(labelText: required ? '$label *' : label),
        validator: required ? _required : null,
        keyboardType: keyboard,
        autofillHints: autofill,
        maxLines: maxLines,
      ),
    );

    return ContentWidth(
      maxWidth: 700,
      child: AsyncView(
        value: cart,
        builder: (cart) {
          if (cart.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: Text('Tu carrito está vacío.')),
            );
          }
          if (_offerMarketing == null) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final shipping = _shippingFor(cart, settings);
          final discount = _discountFor(cart, shipping);

          return Form(
            key: _formKey,
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle('Entrega'),
                  SegmentedButton<DeliveryMethod>(
                    segments: const [
                      ButtonSegment(
                        value: DeliveryMethod.shipping,
                        icon: Icon(Icons.local_shipping_outlined),
                        label: Text('Envío a domicilio'),
                      ),
                      ButtonSegment(
                        value: DeliveryMethod.pickup,
                        icon: Icon(Icons.storefront_outlined),
                        label: Text('Recogida en tienda'),
                      ),
                    ],
                    selected: {_delivery},
                    onSelectionChanged: (selection) =>
                        setState(() => _delivery = selection.single),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _pickup
                        ? 'Sin gastos de envío. Te avisaremos cuando esté listo para recoger.'
                        : settings == null
                        ? ''
                        : shippingRatesText(settings, withPickup: false),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  field(
                    _name,
                    'Nombre y apellidos',
                    required: true,
                    autofill: const [AutofillHints.name],
                  ),
                  field(
                    _email,
                    'Email',
                    required: true,
                    keyboard: TextInputType.emailAddress,
                    autofill: const [AutofillHints.email],
                    focusNode: _emailFocus,
                  ),
                  if (_offerMarketing!)
                    Padding(
                      // Keeps its answer, like the fields.
                      key: const ValueKey('marketing'),
                      padding: const EdgeInsets.only(bottom: 16),
                      child: MarketingQuestionField(
                        busy: _submitting,
                        onChanged: (value) {
                          setState(() => _marketingOptIn = value);
                          // On a phone, a tap here leaves the focus in the
                          // email.
                          _updateContactNotice();
                        },
                        detail: _otherContactEmail
                            ? 'Si eliges Sí, las recibirás en $_accountEmail, '
                                  'el email de tu cuenta, no en el de este '
                                  'pedido.'
                            : null,
                      ),
                    ),
                  field(
                    _phone,
                    'Teléfono',
                    keyboard: TextInputType.phone,
                    autofill: const [AutofillHints.telephoneNumber],
                  ),
                  if (!_pickup) ...[
                    field(
                      _line1,
                      'Dirección',
                      required: true,
                      autofill: const [AutofillHints.streetAddressLine1],
                    ),
                    field(
                      _line2,
                      'Piso, puerta... (opcional)',
                      autofill: const [AutofillHints.streetAddressLine2],
                    ),
                    _PostalCodeAndCity(
                      postalCode: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextFormField(
                          controller: _postalCode,
                          decoration: const InputDecoration(
                            labelText: 'Código postal *',
                            hintText: '28010',
                          ),
                          validator: (v) => (v ?? '').trim().isEmpty
                              ? _requiredError
                              : isSpanishPostalCode(v)
                              ? null
                              : _postalCodeError,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(5),
                          ],
                          autofillHints: const [AutofillHints.postalCode],
                        ),
                      ),
                      city: field(
                        _city,
                        'Ciudad',
                        required: true,
                        autofill: const [AutofillHints.addressCity],
                      ),
                    ),
                    field(
                      _province,
                      'Provincia',
                      autofill: const [AutofillHints.addressState],
                    ),
                  ],
                  field(_notes, 'Notas para Doña Galleta', maxLines: 3),
                  _CouponField(
                    controller: _couponCode,
                    coupon: _coupon,
                    applying: _applyingCoupon,
                    error: _couponError,
                    notApplicable: _coupon != null && discount == 0,
                    onApply: _applyCoupon,
                    onRemove: () => setState(() => _coupon = null),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          for (final item in cart.items)
                            _Row(
                              '${item.quantity} × ${item.product.name}',
                              formatCents(item.lineTotalCents),
                            ),
                          const Divider(height: 24),
                          _Row('Subtotal', formatCents(cart.subtotalCents)),
                          _Row(
                            _pickup ? 'Recogida en tienda' : 'Envío',
                            shipping == 0 ? 'Gratis' : formatCents(shipping),
                          ),
                          if (discount > 0)
                            _Row(
                              'Descuento (${_coupon!.code})',
                              '-${formatCents(discount)}',
                            ),
                          _Row(
                            'Total',
                            formatCents(
                              cart.subtotalCents + shipping - discount,
                            ),
                            bold: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SubmitButton(
                    busy: _submitting,
                    onPressed: _placeOrder,
                    label: 'Realizar pedido',
                    spinner: true,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Te contactaremos para confirmar el pago y los detalles de la personalización.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

const _requiredError = 'Obligatorio';
const _postalCodeError = 'Código postal no válido';

/// Side by side, or one above the other when the text is so large that the
/// words of their errors wouldn't fit in a column.
class _PostalCodeAndCity extends StatelessWidget {
  const _PostalCodeAndCity({required this.postalCode, required this.city});

  final Widget postalCode;
  final Widget city;

  /// The width a field needs not to break a postal code or a word of the
  /// errors.
  double _fieldWidth(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    double widthOf(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    // The field's own padding, and room for the cursor.
    const around = 2 * 16.0 + 4;
    return around +
        [
          widthOf('28010', textTheme.bodyLarge),
          for (final word in '$_requiredError $_postalCodeError'.split(' '))
            widthOf(word, textTheme.bodySmall),
        ].reduce(math.max).ceilToDouble();
  }

  // The brand's font may arrive later, with another width: measured again.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: PaintingBinding.instance.systemFonts,
    builder: (context, _) => LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final width = constraints.maxWidth;
        final needed = _fieldWidth(context);
        final left = math.max(needed, ((width - gap) / 3).floorToDouble());
        final right = (width - gap - left).floorToDouble();
        final fits = right >= needed;
        // A Wrap either way, so the fields keep their text, error and focus.
        return Wrap(
          spacing: gap,
          children: [
            SizedBox(width: fits ? left : width, child: postalCode),
            SizedBox(width: fits ? right : width, child: city),
          ],
        );
      },
    ),
  );
}

/// "Código de descuento" with an "Aplicar" button; once applied, the coupon
/// with a button to remove it.
class _CouponField extends StatelessWidget {
  const _CouponField({
    required this.controller,
    required this.coupon,
    required this.applying,
    required this.error,
    required this.notApplicable,
    required this.onApply,
    required this.onRemove,
  });

  final TextEditingController controller;
  final Coupon? coupon;
  final bool applying;
  final String? error;

  /// Applied, but it gives nothing on this order.
  final bool notApplicable;
  final VoidCallback onApply;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final coupon = this.coupon;
    if (coupon != null) {
      final textTheme = Theme.of(context).textTheme;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.local_offer_outlined),
            title: Text(
              'Cupón ${coupon.code} · ${coupon.valueLabel}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: notApplicable
                ? Text(
                    coupon.discountType == DiscountType.freeShipping
                        ? 'Es de envío gratis: no cambia nada en la recogida '
                              'en tienda.'
                        : 'No se aplica a este pedido.',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.error,
                    ),
                  )
                : coupon.description.isEmpty
                ? null
                : Text(coupon.description),
            trailing: IconButton(
              tooltip: 'Quitar cupón',
              icon: const Icon(Icons.close),
              onPressed: onRemove,
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: 'Código de descuento',
                errorText: error,
              ),
              textCapitalization: TextCapitalization.characters,
              onSubmitted: (_) => onApply(),
            ),
          ),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SubmitButton(
              outlined: true,
              busy: applying,
              onPressed: onApply,
              label: 'Aplicar',
              spinner: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}
