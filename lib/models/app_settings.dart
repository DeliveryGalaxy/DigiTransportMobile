import 'package:flutter/foundation.dart' show kIsWeb;

// Native apps keep calling the public i-deliver3 URL.
// The web build on mobapp.digitransport.gr must stay on the same origin,
// otherwise the browser blocks the request with CORS.
const digiApiBaseUrl = kIsWeb
    ? String.fromEnvironment('DIGI_API_BASE_URL', defaultValue: '/api')
    : 'https://i-deliver3.gr/digitransport/api/prod';

enum AadeEnvironment {
  development('https://mydataapidev.aade.gr'),
  production('https://mydatapi.aade.gr/myDATA');

  const AadeEnvironment(this.baseUrl);

  final String baseUrl;

  bool get isProduction => this == AadeEnvironment.production;

  static AadeEnvironment fromStorage(String? value) {
    return value == AadeEnvironment.production.name
        ? AadeEnvironment.production
        : AadeEnvironment.development;
  }
}

class AppSettings {
  const AppSettings({
    this.username = '',
    this.afm = '',
    this.subscriptionKey = '',
    this.environment = AadeEnvironment.development,
    this.token = '',
    this.companyId = 0,
    this.companyConfirmed = false,
    this.companyName = '',
    this.companyAfm = '',
    this.firstName = '',
    this.lastName = '',
    this.identityUserId = '',
    this.pin = '',
    this.isMetaforiki = false,
    this.isContainer = false,
    this.isOther = false,
    this.isMetaforeas = true,
  });

  final String username;
  final String afm;
  final String subscriptionKey;
  final AadeEnvironment environment;
  final String token;
  final int companyId;
  final bool companyConfirmed;
  final String companyName;
  final String companyAfm;
  final String firstName;
  final String lastName;
  final String identityUserId;
  final String pin;
  final bool isMetaforiki;
  final bool isContainer;
  final bool isOther;
  final bool isMetaforeas;

  bool get shouldDisplayPlated => isMetaforiki || isContainer;

  bool get isLoggedIn => token.trim().isNotEmpty;

  bool get isReady =>
      companyConfirmed &&
      companyId > 0 &&
      firstName.trim().isNotEmpty &&
      lastName.trim().isNotEmpty &&
      identityUserId.trim().isNotEmpty &&
      isLoggedIn;

  AppSettings copyWith({
    String? username,
    String? afm,
    String? subscriptionKey,
    AadeEnvironment? environment,
    String? token,
    int? companyId,
    bool? companyConfirmed,
    String? companyName,
    String? companyAfm,
    String? firstName,
    String? lastName,
    String? identityUserId,
    String? pin,
    bool? isMetaforiki,
    bool? isContainer,
    bool? isOther,
    bool? isMetaforeas,
  }) {
    return AppSettings(
      username: username ?? this.username,
      afm: afm ?? this.afm,
      subscriptionKey: subscriptionKey ?? this.subscriptionKey,
      environment: environment ?? this.environment,
      token: token ?? this.token,
      companyId: companyId ?? this.companyId,
      companyConfirmed: companyConfirmed ?? this.companyConfirmed,
      companyName: companyName ?? this.companyName,
      companyAfm: companyAfm ?? this.companyAfm,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      identityUserId: identityUserId ?? this.identityUserId,
      pin: pin ?? this.pin,
      isMetaforiki: isMetaforiki ?? this.isMetaforiki,
      isContainer: isContainer ?? this.isContainer,
      isOther: isOther ?? this.isOther,
      isMetaforeas: isMetaforeas ?? this.isMetaforeas,
    );
  }
}
