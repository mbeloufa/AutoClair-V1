import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'premium_catalog.dart';
import 'premium_service.dart';

class PremiumPage extends StatefulWidget {
  const PremiumPage({super.key});

  @override
  State<PremiumPage> createState() => _PremiumPageState();
}

class _PremiumPageState extends State<PremiumPage> {
  final _service = PremiumService();

  PremiumState? _state;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final state = await _service.load();
      if (!mounted) return;
      setState(() => _state = state);
    } on PremiumException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _purchase(PremiumOffer offer) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final state = await _service.purchase(offer);
      if (!mounted) return;
      setState(() => _state = state);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Premium est actif. Merci !')),
      );
    } on PremiumPurchaseCancelled {
      // Une annulation utilisateur ne doit pas etre affichee comme une erreur.
    } on PremiumException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _purchasePack(PackOffer offer) async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final result = await _service.purchasePack(offer);
      if (!mounted) return;
      setState(() => _state = result);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Votre solde a été synchronisé.')),
      );
    } on PremiumPurchaseCancelled {
      // Pas d'erreur à montrer en cas d'annulation.
    } on PremiumException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openManagement() async {
    final link = _state?.managementUrl;
    if (link == null || link.isEmpty) return;
    final uri = Uri.tryParse(link);
    if (uri == null || !(uri.scheme == 'https')) return;
    await launchUrl(uri,mode: LaunchMode.externalApplication);
  }

  Future<void> _restore() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final state = await _service.restore();
      if (!mounted) return;
      setState(() => _state = state);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            state.active
                ? 'Vos achats ont été restaurés.'
                : 'Aucun abonnement Premium actif trouvé.',
          ),
        ),
      );
    } on PremiumException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Abonnement et crédits')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              if (_state != null) ...[
                Text(_state!.active ? 'RoadMap Auto Plus' : 'Mon utilisation',
                  style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 12),
                CommercialBalancesView(balances: _state!.balances),
              ],
              const SizedBox(height: 16),
              ExpansionTile(
                title: const Text('Comparer les formules'),
                children: const [
                  _PlanSummary(title: PremiumCatalog.freeTitle, benefits: PremiumCatalog.freeBenefits),
                  SizedBox(height: 10),
                  _PlanSummary(title: PremiumCatalog.premiumTitle, benefits: [
                    'Des analyses et bilans supplémentaires selon la formule.',
                    'Vos résultats restent accessibles après la fin de l’abonnement.',
                  ], highlighted: true),
                ],
              ),
              if (!_loading && _error == null && _state?.salesEnabled == true && _state!.packOffers.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('Crédits sans abonnement'),
                for (final offer in _state!.packOffers)
                  _PackPurchaseCard(offer: offer, busy: _busy, onPressed: () => _purchasePack(offer)),
              ],
              const SizedBox(height: 20),
              if (_loading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(),
                  ),
                )
              else
                _buildPurchaseArea(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPurchaseArea(BuildContext context) {
    final state = _state;

    if (_error != null) {
      return _MessageCard(
        icon: Icons.error_outline,
        title: 'Impossible de continuer',
        message: _error!,
        actionLabel: 'Réessayer',
        onAction: _busy ? null : _load,
      );
    }

    if (state == null) {
      return _MessageCard(
        icon: Icons.refresh,
        title: 'Actualisation nécessaire',
        message: 'Actualisez Premium pour continuer.',
        actionLabel: 'Actualiser',
        onAction: _busy ? null : _load,
      );
    }

    if (!state.salesEnabled) {
      return Column(
        children: [
          _MessageCard(
            icon: state.active ? Icons.verified_outlined : Icons.info_outline,
            title: state.active ? 'Abonnement actuel reconnu' : 'Achats en préparation',
            message: state.active
                ? 'Votre abonnement reste reconnu.'
                : 'Aucun achat disponible pour le moment.',
          ),
          const SizedBox(height: 12),
          if (state.configured)
            OutlinedButton.icon(
              onPressed: _busy ? null : _restore,
              icon: const Icon(Icons.restore),
              label: const Text('Restaurer mes achats'),
            ),
          if (state.managementUrl?.startsWith('https://') == true)
            TextButton.icon(
              onPressed: _openManagement,
              icon: const Icon(Icons.open_in_new),
              label: const Text('Gérer/résilier mon abonnement'),
            ),
        ],
      );
    }

    if (state.active) {
      return Column(
        children: [
          const _MessageCard(
            icon: Icons.verified_outlined,
            title: 'RoadMap Auto Plus actif',
            message:
                'Vos droits sont vérifiés avant chaque utilisation.',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _restore,
            icon: const Icon(Icons.restore),
            label: const Text('Restaurer mes achats'),
          ),
        ],
      );
    }

    if (!state.configured) {
      return _MessageCard(
        icon: Icons.lock_clock_outlined,
        title: 'Premium bientôt disponible',
        message:
            state.message ??
            'Les abonnements seront proposés ici dès que les achats Store seront ouverts.',
      );
    }

    if (state.offers.isEmpty) {
      return Column(
        children: [
          _MessageCard(
            icon: Icons.storefront_outlined,
            title: 'Offres indisponibles',
            message:
                state.message ??
                'Aucune offre Premium n’est disponible sur ce store pour le moment.',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _restore,
            icon: const Icon(Icons.restore),
            label: const Text('Restaurer mes achats'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Choisissez votre formule',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Le prix affiché est celui de votre store.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        for (final offer in state.offers) ...[
          _OfferCard(
            offer: offer,
            busy: _busy,
            onPressed: () => _purchase(offer),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 2),
        OutlinedButton.icon(
          onPressed: _busy ? null : _restore,
          icon: const Icon(Icons.restore),
          label: const Text('Restaurer mes achats'),
        ),
        const SizedBox(height: 10),
        Text(
          'L’abonnement se renouvelle via votre App Store ou Google Play. '
          'Vous pouvez le gérer depuis les réglages de votre store.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class CommercialBalancesView extends StatelessWidget {
  const CommercialBalancesView({required this.balances, super.key});
  final Map<String,dynamic> balances;

  String _creditLabel(String key) => switch (key) {
    'document' => 'Analyses de documents',
    'vehicle_360' => 'Bilans 360',
    _ => key.replaceAll('_', ' '),
  };

  String _creditTotal(Map raw) {
    final values = ['subscription', 'purchased', 'offered'].map((key) => raw[key]);
    if (values.any((v) => v is! num || v < 0)) return 'À vérifier';
    return '${values.cast<num>().fold<num>(0, (a, b) => a + b)}';
  }

  @override
  Widget build(BuildContext context) {
    if (balances.isEmpty) {
      return const Text('Crédits non affichables pour le moment.');
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Mes crédits', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final entry in balances.entries)
              if (entry.value is Map)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_creditLabel(entry.key)),
                  trailing: Text(_creditTotal(entry.value as Map)),
                ),
          ],
        ),
      ),
    );
  }
}

class _PackPurchaseCard extends StatelessWidget {
  const _PackPurchaseCard({
    required this.offer, required this.busy, required this.onPressed,
  });
  final PackOffer offer;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(offer.catalog.name),
      subtitle: Text('${offer.quantity} crédit(s) · ${offer.price}'),
      trailing: FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(88, 48), padding: const EdgeInsets.symmetric(horizontal: 12)),
        onPressed: busy ? null : onPressed,
        child: const Text('Acheter'),
      ),
    );
  }
}

class _PlanSummary extends StatelessWidget {
  const _PlanSummary({
    required this.title,
    required this.benefits,
    this.highlighted = false,
  });

  final String title;
  final List<String> benefits;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      elevation: highlighted ? 1 : 0,
      color: highlighted
          ? scheme.primaryContainer.withValues(alpha: 0.5)
          : null,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            for (final benefit in benefits)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 20,
                      color: highlighted
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 9),
                    Expanded(child: Text(benefit)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.offer,
    required this.busy,
    required this.onPressed,
  });

  final PremiumOffer offer;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    offer.label,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    offer.price,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(88, 48), padding: const EdgeInsets.symmetric(horizontal: 12)),
              onPressed: busy ? null : onPressed,
              child: const Text('Choisir'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Icon(icon, size: 34),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
            if (actionLabel != null) ...[
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
