import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/analytics/cookie_consent.dart';
import '../../core/env.dart';
import '../../core/auth.dart';
import '../../repositories/profile_repository.dart';
import '../../core/theme.dart';
import '../../models/category.dart';
import '../../repositories/cart_repository.dart';
import '../../repositories/catalog_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/decor.dart';
import '../../widgets/social_icons.dart';

/// Layout shared by every storefront page: header with the wordmark,
/// category menu, cart / account actions and the footer.
class StoreShell extends ConsumerWidget {
  const StoreShell({super.key, required this.child});

  final Widget child;

  /// From this width the header shows the category menu; below it, the
  /// menu is in the drawer.
  static const wideBreakpoint = 900.0;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= wideBreakpoint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isWide = StoreShell.isWide(context);
    final tree = ref.watch(categoryTreeProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: isWide ? 96 : 64,
        title: InkWell(
          onTap: () => context.go('/'),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: StoreLogo(height: isWide ? 64 : 40),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Buscar',
            icon: const Icon(Icons.search),
            onPressed: () => context.go('/buscar'),
          ),
          const _CartButton(),
          const _AccountButton(),
          const SizedBox(width: 8),
        ],
        bottom: isWide && tree.isNotEmpty
            ? PreferredSize(
                preferredSize: const Size.fromHeight(60),
                child: _CategoryMenuBar(tree: tree),
              )
            : null,
      ),
      drawer: isWide ? null : _CategoryDrawer(tree: tree),
      // `child` is the nested Navigator of the ShellRoute: it must fill the
      // body. Each page scrolls on its own inside a [StorePage].
      body: child,
    );
  }
}

/// Scrollable page body with the footer, used by every storefront route.
class StorePage extends StatelessWidget {
  const StorePage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return StoreBackdrop(
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: child),
          // Keeps the footer at the bottom on short pages.
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Align(alignment: Alignment.bottomCenter, child: _Footer()),
          ),
        ],
      ),
    );
  }
}

class _CategoryMenuBar extends StatelessWidget {
  const _CategoryMenuBar({required this.tree});

  final List<CategoryNode> tree;

  @override
  Widget build(BuildContext context) {
    final currentPath = GoRouterState.of(context).uri.path;

    return Container(
      height: 60,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.forest, width: 0.5)),
      ),
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              for (final node in tree)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _CategoryMenuButton(
                    node: node,
                    currentPath: currentPath,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Header menu entry, selected when the category or one of its
/// sub-categories is open.
class _CategoryMenuButton extends StatelessWidget {
  const _CategoryMenuButton({required this.node, required this.currentPath});

  final CategoryNode node;
  final String currentPath;

  bool get _isSelected =>
      currentPath == '/c/${node.category.slug}' ||
      node.children.any((c) => currentPath == '/c/${c.slug}');

  // Goes straight to the category, which lists its sub-categories' products
  // too and shows the sub-categories as buttons to narrow down.
  @override
  Widget build(BuildContext context) => CategoryTabButton(
    label: node.category.name,
    selected: _isSelected,
    onPressed: () => context.go('/c/${node.category.slug}'),
  );
}

class _CategoryDrawer extends StatelessWidget {
  const _CategoryDrawer({required this.tree});

  final List<CategoryNode> tree;

  @override
  Widget build(BuildContext context) {
    void go(String path) {
      Navigator.of(context).pop();
      context.go(path);
    }

    return Drawer(
      backgroundColor: AppColors.sageLight,
      child: ListView(
        children: [
          DrawerHeader(
            // The logo's own background, so it doesn't show as a box.
            decoration: const BoxDecoration(color: AppColors.sage),
            child: Center(child: StoreLogo(height: 56)),
          ),
          ListTile(
            leading: const Icon(Icons.home_outlined),
            title: const Text('Inicio'),
            onTap: () => go('/'),
          ),
          for (final node in tree)
            ListTile(
              title: Text(node.category.name),
              onTap: () => go('/c/${node.category.slug}'),
            ),
        ],
      ),
    );
  }
}

class _CartButton extends ConsumerWidget {
  const _CartButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartProvider).value?.itemCount ?? 0;
    return IconButton(
      tooltip: 'Carrito',
      onPressed: () => context.go('/cart'),
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        backgroundColor: AppColors.mauve,
        child: const Icon(Icons.shopping_bag_outlined),
      ),
    );
  }
}

class _AccountButton extends ConsumerWidget {
  const _AccountButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final isAdmin = ref.watch(isAdminProvider).value ?? false;

    if (user == null) {
      return IconButton(
        tooltip: 'Iniciar sesión',
        onPressed: () => context.go('/login'),
        icon: const Icon(Icons.account_circle_outlined),
      );
    }

    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.person_outline),
          onPressed: () => context.go('/profile'),
          child: const Text('Mi perfil'),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.receipt_long_outlined),
          onPressed: () => context.go('/orders'),
          child: const Text('Mis pedidos'),
        ),
        if (isAdmin)
          MenuItemButton(
            leadingIcon: const Icon(Icons.dashboard_outlined),
            onPressed: () => context.go('/admin'),
            child: const Text('Administración'),
          ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.logout),
          onPressed: () => ref.read(authProvider.notifier).signOut(),
          child: const Text('Cerrar sesión'),
        ),
      ],
      builder: (context, controller, _) => IconButton(
        tooltip: user.email ?? 'Cuenta',
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(Icons.account_circle),
      ),
    );
  }
}

class _Footer extends ConsumerWidget {
  const _Footer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(shopSettingsProvider).value;
    final heading = Theme.of(
      context,
    ).textTheme.headlineMedium?.copyWith(color: AppColors.cream);
    const body = TextStyle(color: AppColors.cream);

    // As the standalone pages' footer (SITE_CSS in server/services/seo.ts):
    // one row from 960 px; on tablets the wordmark centred on top and the
    // link columns centred below it; on phones everything from the left.
    final width = MediaQuery.sizeOf(context).width;
    final centred = width >= 600 && width < 960;
    final wordmark = Column(
      crossAxisAlignment: centred
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          shopName,
          style: AppTheme.wordmark(size: 40, color: AppColors.cream),
        ),
        const SizedBox(height: 4),
        Text(
          'Diseñado y hecho a mano en España.',
          style: body,
          textAlign: centred ? TextAlign.center : TextAlign.start,
        ),
      ],
    );
    final columns = [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Contacto', style: heading),
          const SizedBox(height: 8),
          if (settings?.contactEmail != null)
            Text(settings!.contactEmail!, style: body),
          if (settings?.contactPhone != null)
            Text(settings!.contactPhone!, style: body),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Información', style: heading),
          // Links back to back: each one is a full tap target
          // (_footerLinkHeight), which keeps the lines' rhythm.
          const SizedBox(height: 8),
          _FooterLink(
            'Sobre nosotras',
            onTap: () => launchUrl(Env.sitePage('nosotros')),
          ),
          _FooterLink(
            'Preguntas frecuentes',
            onTap: () => launchUrl(Env.sitePage('preguntas-frecuentes')),
          ),
          _FooterLink(
            'Política de privacidad',
            onTap: () => launchUrl(Env.sitePage('privacidad.html')),
          ),
          // Lets visitors change their analytics cookies choice at any time.
          if (ref.read(cookieConsentProvider.notifier).available)
            _FooterLink(
              'Cookies',
              onTap: ref.read(cookieConsentProvider.notifier).reopen,
            ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Síguenos', style: heading),
          const SizedBox(height: 8),
          for (final network in SocialNetwork.values) _SocialLink(network),
        ],
      ),
    ];

    return Container(
      margin: const EdgeInsets.only(top: 64),
      color: AppColors.cocoa,
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      child: Column(
        children: [
          // A running stitch along the top edge, like a hem.
          const StitchDivider(width: 240, color: AppColors.cream),
          const SizedBox(height: 20),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              // The link columns wrap as a group: when the row is too narrow
              // the wordmark goes on top and the three columns stay together
              // below it (no column left alone on a tablet's second row).
              // Top-aligned, so the column headings share a line.
              // Full width, so the alignment places the runs within it.
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 64,
                  runSpacing: 24,
                  alignment: centred
                      ? WrapAlignment.center
                      : WrapAlignment.spaceBetween,
                  children: [
                    wordmark,
                    Wrap(
                      spacing: 64,
                      runSpacing: 24,
                      alignment: centred
                          ? WrapAlignment.center
                          : WrapAlignment.start,
                      children: columns,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How tall a footer link is: 44 px on touch screens (Android/iOS, including
/// mobile browsers, or any window narrower than 600 px), as Apple's and
/// WCAG 2.5.5's tap target; 24 px with a mouse, the 20 px lines 4 px apart.
double _footerLinkHeight(BuildContext context) {
  final platform = Theme.of(context).platform;
  final touch =
      platform == TargetPlatform.android ||
      platform == TargetPlatform.iOS ||
      MediaQuery.sizeOf(context).width < 600;
  return touch ? 44 : 24;
}

class _FooterLink extends StatelessWidget {
  const _FooterLink(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: _footerLinkHeight(context)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: AppColors.cream,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.cream,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A profile of the shop: its icon and name, opening in a new tab / the
/// network's app.
class _SocialLink extends StatelessWidget {
  const _SocialLink(this.network);

  final SocialNetwork network;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      link: true,
      // It leaves the shop (a new tab / the network's app): say so.
      label: '${network.label} de $shopName (se abre en una pestaña nueva)',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => launchUrl(
          Uri.parse(network.url),
          mode: LaunchMode.externalApplication,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: _footerLinkHeight(context)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SocialIcon(network),
              const SizedBox(width: 8),
              Text(
                network.label,
                style: const TextStyle(
                  color: AppColors.cream,
                  decoration: TextDecoration.underline,
                  decorationColor: AppColors.cream,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "Doña Galleta" logo. The image has the page's sage background
/// ([AppColors.sage]), so it only blends in on that background.
class StoreLogo extends StatelessWidget {
  const StoreLogo({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/logo.jpg',
      height: height,
      semanticLabel: 'Doña Galleta',
      filterQuality: FilterQuality.medium,
    );
  }
}
