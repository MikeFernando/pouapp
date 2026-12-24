/// Runtime API wiring for the PouApp backend.
///
/// Defaults to the Railway production host. A local override is only used
/// when `--dart-define=API_BASE_URL=...` is passed explicitly.
/// Force the old simulated auth with `--dart-define=USE_SIMULATED_AUTH=true`.
class ApiConfig {
  const ApiConfig._();

  static const String _definedBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Public Railway URL (no custom domain required).
  static const String productionBaseUrl =
      'https://pouapp-api-production.up.railway.app';

  static const bool useSimulatedAuth = bool.fromEnvironment(
    'USE_SIMULATED_AUTH',
    defaultValue: false,
  );

  static bool get useRemoteApi => !useSimulatedAuth;

  static String get baseUrl {
    if (_definedBaseUrl.isNotEmpty) return _definedBaseUrl;
    return productionBaseUrl;
  }

  /// App Store subscription product. Must match App Store Connect.
  static const String appleSubscriptionProductId = String.fromEnvironment(
    'APPLE_SUBSCRIPTION_PRODUCT_ID',
    defaultValue: 'pouapp.hortifruti.monthly',
  );

  /// Stripe Payment Link (admin / tooling). Override with dart-define.
  static const String stripePaymentLinkUrl = String.fromEnvironment(
    'STRIPE_PAYMENT_LINK_URL',
    defaultValue: 'https://buy.stripe.com/test_fZu9ATglqdAY6PI2FPfIs00',
  );

  /// Your WhatsApp in international digits (country + DDD + number).
  /// Example BR: `5511999998888`. Override with
  /// `--dart-define=SUPPORT_WHATSAPP_DIGITS=...`.
  static const String supportWhatsAppDigits = String.fromEnvironment(
    'SUPPORT_WHATSAPP_DIGITS',
    defaultValue: '5515992639023',
  );
}
