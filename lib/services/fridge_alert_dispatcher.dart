import '../models/product.dart';
import 'in_app_push_service.dart';
import 'notification_service.dart';

enum FridgeAlertKind { expired, criticalSoon, amberSoon, earlyReminder }

class FridgeAlertDispatcher {
  FridgeAlertDispatcher._();

  static const int _aggregateNotificationId = 0x46521130;

  static Future<void> dispatchFridgeSessionSummary({
    required int spoiledCount,
    required int soonCount,
    required int reminderCount,
    required int reminderLeadDays,
  }) async {
    if (spoiledCount <= 0 && soonCount <= 0 && reminderCount <= 0) {
      return;
    }
    final parts = <String>[];
    if (spoiledCount > 0) {
      parts.add(_spoiledPhrase(spoiledCount));
    }
    if (soonCount > 0) {
      parts.add(_soonPhrase(soonCount));
    }
    if (reminderCount > 0) {
      parts.add(_reminderPhrase(reminderCount, reminderLeadDays));
    }
    final body = _joinRussianAnd(parts);
    final accent = spoiledCount > 0
        ? InAppPushAccent.danger
        : soonCount > 0
            ? InAppPushAccent.warning
            : InAppPushAccent.info;
    await NotificationService.instance.show(
      id: _aggregateNotificationId,
      title: 'Срок годности',
      body: body,
    );
    InAppPushService.instance.show(
      title: 'Срок годности',
      body: body,
      accent: accent,
    );
  }

  static String _productWord(int n) {
    final m = n % 100;
    if (m >= 11 && m <= 14) {
      return 'продуктов';
    }
    switch (n % 10) {
      case 1:
        return 'продукт';
      case 2:
      case 3:
      case 4:
        return 'продукта';
      default:
        return 'продуктов';
    }
  }

  static String _spoiledPhrase(int n) {
    final w = _productWord(n);
    if (n == 1) {
      return '1 $w уже испорчен';
    }
    final m = n % 100;
    if (m >= 11 && m <= 14) {
      return '$n $w уже испорчено';
    }
    switch (n % 10) {
      case 2:
      case 3:
      case 4:
        return '$n $w уже испорчены';
      default:
        return '$n $w уже испорчено';
    }
  }

  static String _soonPhrase(int n) {
    final w = _productWord(n);
    if (n == 1) {
      return '1 $w скоро испортится';
    }
    return '$n $w скоро испортятся';
  }

  static String _reminderPhrase(int n, int leadDays) {
    final w = _productWord(n);
    return '$n $w — напоминание за $leadDays дн. до срока';
  }

  static String _joinRussianAnd(List<String> parts) {
    if (parts.isEmpty) {
      return '';
    }
    if (parts.length == 1) {
      return parts.first;
    }
    if (parts.length == 2) {
      return '${parts[0]} и ${parts[1]}';
    }
    return '${parts.sublist(0, parts.length - 1).join(', ')} и ${parts.last}';
  }

  static Future<void> dispatch({
    required FridgeAlertKind kind,
    required Product product,
  }) async {
    final payload = _payloadFor(kind, product);
    await NotificationService.instance.show(
      id: payload.notificationId,
      title: payload.title,
      body: payload.body,
    );
    InAppPushService.instance.show(
      title: payload.title,
      body: payload.body,
      accent: payload.accent,
    );
  }

  static Future<void> dispatchDemoPush() async {
    final demo = Product(
      id: 'demo_push',
      name: 'Молоко 3,2%',
      expiryDate: DateTime.now(),
      quantity: 1,
      category: 'Молочное',
      allergens: const [],
    );
    await dispatch(kind: FridgeAlertKind.criticalSoon, product: demo);
  }

  static _FridgeAlertPayload _payloadFor(FridgeAlertKind kind, Product product) {
    final idHash = product.id.hashCode & 0x3fffffff;
    switch (kind) {
      case FridgeAlertKind.expired:
        return _FridgeAlertPayload(
          notificationId: idHash,
          title: 'Просрочка',
          body: '${product.name} испортился',
          accent: InAppPushAccent.danger,
        );
      case FridgeAlertKind.criticalSoon:
        return _FridgeAlertPayload(
          notificationId: idHash + 1,
          title: 'Срок годности',
          body: '${product.name} скоро испортится',
          accent: InAppPushAccent.danger,
        );
      case FridgeAlertKind.amberSoon:
        return _FridgeAlertPayload(
          notificationId: idHash + 2,
          title: 'Срок годности',
          body: '${product.name} скоро закончится',
          accent: InAppPushAccent.warning,
        );
      case FridgeAlertKind.earlyReminder:
        return _FridgeAlertPayload(
          notificationId: idHash + 3,
          title: 'Напоминание',
          body: 'Через несколько дней истечет срок у ${product.name}',
          accent: InAppPushAccent.info,
        );
    }
  }
}

class _FridgeAlertPayload {
  const _FridgeAlertPayload({
    required this.notificationId,
    required this.title,
    required this.body,
    required this.accent,
  });

  final int notificationId;
  final String title;
  final String body;
  final InAppPushAccent accent;
}
