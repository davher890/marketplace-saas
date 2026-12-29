import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/order.dart';
import '../repositories/api_client.dart';
import 'decor.dart';

const shopName = 'Doña Galleta';

/// The browser tab title, "Lápices con nombre · Doña Galleta" for [name], or
/// [full] as given. Search engines read it once the app has loaded, so it
/// matches the title the API puts in the page (server/services/seo.ts).
/// Pages without one show the shop's name (set around each shell in the
/// router).
///
/// Only the page on top sets it, and it sets it again when it comes back on
/// top: after Back from a product the tab (and the page view analytics
/// records for the category's address) shows the category, not the product.
class PageTitle extends StatelessWidget {
  const PageTitle({super.key, this.name, this.full, required this.child});

  final String? name;
  final String? full;
  final Widget child;

  String get title =>
      full ?? (name == null || name!.isEmpty ? shopName : '$name · $shopName');

  @override
  Widget build(BuildContext context) {
    // Like Flutter's Title, but a page covered by another one (still built
    // underneath) doesn't take the tab back. The child is returned as is
    // either way, so its state survives the page going in and out of focus.
    if (ModalRoute.isCurrentOf(context) ?? true) {
      SystemChrome.setApplicationSwitcherDescription(
        ApplicationSwitcherDescription(
          label: title,
          primaryColor: AppColors.forest.toARGB32(),
        ),
      );
    }
    return child;
  }
}

/// Renders loading / error / data states of an [AsyncValue] consistently.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.value,
    required this.builder,
    this.onRetry,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return value.when(
      data: builder,
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 40, color: AppColors.cocoa),
              const SizedBox(height: 12),
              Text(describeError(error), textAlign: TextAlign.center),
              if (onRetry != null) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: onRetry,
                  child: const Text('Reintentar'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Spanish messages for the API's error codes (sign in, passwords...).
const _errorMessages = {
  'invalid_credentials': 'Email o contraseña incorrectos.',
  'email_not_confirmed':
      'Confirma tu email antes de entrar: revisa tu bandeja de entrada.',
  'user_already_exists': 'Ya hay una cuenta con ese email.',
  'email_exists': 'Ya hay una cuenta con ese email.',
  'email_address_invalid': 'Email no válido.',
  'weak_password': 'La contraseña es demasiado débil.',
  'same_password': 'La nueva contraseña tiene que ser distinta de la actual.',
  'wrong_password': 'La contraseña actual no es correcta.',
  'current_password_required': 'Escribe tu contraseña actual.',
  'over_request_rate_limit':
      'Demasiados intentos. Espera unos minutos y vuelve a probar.',
  'over_email_send_rate_limit':
      'Demasiados emails enviados. Espera unos minutos y vuelve a probar.',
  'signup_disabled': 'Ahora mismo no se pueden crear cuentas.',
  'session_expired': 'Tu sesión ha caducado. Vuelve a iniciar sesión.',
  'session_not_found': 'Tu sesión ha caducado. Vuelve a iniciar sesión.',
  'refresh_token_not_found': 'Tu sesión ha caducado. Vuelve a iniciar sesión.',
  'refresh_token_already_used':
      'Tu sesión ha caducado. Vuelve a iniciar sesión.',
  'coupon_not_found': 'Ese código de descuento no existe.',
  'coupon_inactive': 'Ese código de descuento ya no está disponible.',
  'coupon_not_started': 'Ese código de descuento todavía no se puede usar.',
  'coupon_expired': 'Ese código de descuento ha caducado.',
  'coupon_already_used': 'Ya has usado este código de descuento.',
  'coupon_not_applicable':
      'Ese código de descuento no se aplica a este pedido.',
  'coupon_code_taken': 'Ya hay un cupón con ese código.',
  'supplier_name_taken': 'Ya hay un proveedor con ese nombre.',
};

/// Human readable message for API / network errors.
String describeError(Object error) {
  if (error is ApiException) return _errorMessages[error.code] ?? error.message;
  return error.toString();
}

/// Shows snack bars from outside the widget tree (notifications, email links).
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Centers content and caps its width on large screens.
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = 1100,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: padding ?? const EdgeInsets.symmetric(horizontal: 16),
          child: child,
        ),
      ),
    );
  }
}

/// Product image with a soft placeholder when missing or failing to load.
class ProductImageView extends StatelessWidget {
  const ProductImageView({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
  });

  final String? url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(
      color: AppColors.sageLight,
      child: Center(
        child: Icon(Icons.image_outlined, size: 40, color: AppColors.forest),
      ),
    );
    if (url == null) return placeholder;
    return Image.network(
      url!,
      fit: fit,
      errorBuilder: (_, _, _) => placeholder,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const ColoredBox(color: AppColors.sageLight),
    );
  }
}

class OrderStatusChip extends StatelessWidget {
  const OrderStatusChip(this.status, {super.key});

  final OrderStatus status;

  static Color colorOf(OrderStatus status) => switch (status) {
    OrderStatus.received => const Color(0xFFE8C872),
    OrderStatus.processing => const Color(0xFFA8C5DA),
    OrderStatus.ready => const Color(0xFF9FD1C7),
    OrderStatus.shipped => const Color(0xFFB9A8DA),
    OrderStatus.delivered => AppColors.sage,
    OrderStatus.cancelled => const Color(0xFFDDB0B0),
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colorOf(status),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.ink,
        ),
      ),
    );
  }
}

/// "Pagado" / "Sin pagar", next to the [OrderStatusChip].
class PaymentChip extends StatelessWidget {
  const PaymentChip({super.key, required this.paid});

  final bool paid;

  static const paidColor = Color(0xFF9CC5A1);
  static const unpaidColor = Color(0xFFE59A6B);

  @override
  Widget build(BuildContext context) {
    final color = paid ? paidColor : unpaidColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 1.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            paid ? Icons.check : Icons.schedule,
            size: 14,
            color: AppColors.ink,
          ),
          const SizedBox(width: 4),
          Text(
            paid ? 'Pagado' : 'Sin pagar',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 32, bottom: 24),
      child: Column(
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.displaySmall,
          ),
          const SizedBox(height: 4),
          const StitchDivider(width: 140),
        ],
      ),
    );
  }
}

/// Pill-shaped tab: white, dark green when [selected], easing between the
/// two. Used for categories in the header and for sub-categories on a
/// category page.
class CategoryTabButton extends StatelessWidget {
  const CategoryTabButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(40),
        boxShadow: [
          BoxShadow(
            color: (selected ? AppColors.forest : AppColors.chocolate)
                .withValues(alpha: selected ? 0.28 : 0.06),
            blurRadius: selected ? 12 : 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: selected ? AppColors.forest : AppColors.surface,
          foregroundColor: selected ? AppColors.cream : AppColors.ink,
          overlayColor: selected ? AppColors.cream : AppColors.forest,
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
          shape: const StadiumBorder(),
          elevation: 0,
          animationDuration: const Duration(milliseconds: 200),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    );
  }
}

/// The button that sends a form. While [busy] it's disabled like any other,
/// for the eye and for screen readers, but it keeps the keyboard focus, which
/// a plain disabled button hands over to whatever comes next.
class SubmitButton extends StatefulWidget {
  const SubmitButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
    this.spinner = false,
    this.outlined = false,
    this.style,
  });

  final String label;
  final bool busy;

  /// Null when the form can't be sent yet: then it's a plain disabled button.
  final VoidCallback? onPressed;

  /// Whether a spinner takes the place of [label] while [busy].
  final bool spinner;

  /// An [OutlinedButton] instead of a [FilledButton].
  final bool outlined;
  final ButtonStyle? style;

  @override
  State<SubmitButton> createState() => _SubmitButtonState();
}

class _SubmitButtonState extends State<SubmitButton> {
  final _button = FocusNode();

  /// Around the button: holds the focus while the button can't.
  late final _holder = FocusNode(canRequestFocus: widget.busy);

  @override
  void didUpdateWidget(SubmitButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.busy == oldWidget.busy) return;
    final (from, to) = widget.busy ? (_button, _holder) : (_holder, _button);
    to.canRequestFocus = widget.busy || widget.onPressed != null;
    if (from.hasPrimaryFocus && to.canRequestFocus) to.requestFocus();
    if (!widget.busy) _holder.canRequestFocus = false;
  }

  @override
  void dispose() {
    _button.dispose();
    _holder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.busy;
    final onPressed = busy ? null : widget.onPressed;
    final spinning = busy && widget.spinner;
    // The label stays underneath, for its name and so the button keeps its size.
    final child = Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: spinning ? 0 : 1,
          alwaysIncludeSemantics: true,
          child: Text(widget.label),
        ),
        if (spinning)
          const Positioned.fill(
            child: ExcludeSemantics(
              child: OverflowBox(
                minWidth: 20,
                maxWidth: 20,
                minHeight: 20,
                maxHeight: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
      ],
    );
    final button = widget.outlined
        ? OutlinedButton(
            focusNode: _button,
            style: widget.style,
            onPressed: onPressed,
            child: child,
          )
        : FilledButton(
            focusNode: _button,
            style: widget.style,
            onPressed: onPressed,
            child: child,
          );
    // One control for screen readers: the button, focused through the holder.
    return MergeSemantics(
      child: Focus(
        focusNode: _holder,
        includeSemantics: false,
        child: ListenableBuilder(
          listenable: _holder,
          builder: (context, child) => Semantics(
            focusable: busy ? true : null,
            focused: busy ? _holder.hasPrimaryFocus : null,
            child: FocusRing(
              visible:
                  _holder.hasPrimaryFocus &&
                  FocusManager.instance.highlightMode ==
                      FocusHighlightMode.traditional,
              child: child!,
            ),
          ),
          child: button,
        ),
      ),
    );
  }
}
