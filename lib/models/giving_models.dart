/// How the congregation gives. Exactly one method is shown on the giving
/// slide at a time, because a projector card that carries a bank account, a
/// QR code and a wallet address at once is unreadable from the back row.
///
/// Bank transfer is the default: it is the way most Nigerian congregations
/// already give, and it needs no provider account or internet connection.
enum GivingMethod {
  bank('bank'),
  link('link'),
  crypto('crypto');

  const GivingMethod(this.value);

  final String value;

  static GivingMethod fromValue(Object? value) {
    for (final method in values) {
      if (method.value == value) return method;
    }
    return bank;
  }
}

/// Where the church's bank account lives, which decides what the transfer
/// details look like. Nigeria is the default because that is where most of
/// Chancel's congregations are; the other two make the same slide work for a
/// church sending or receiving USD or an international wire.
enum BankRegion {
  nigeria('nigeria', 'Nigeria', 'NGN'),
  unitedStates('united_states', 'United States', 'USD'),
  international('international', 'International', '');

  const BankRegion(this.value, this.label, this.currency);

  final String value;
  final String label;
  final String currency;

  static BankRegion fromValue(Object? value) {
    for (final region in values) {
      if (region.value == value) return region;
    }
    return nigeria;
  }
}

/// The church's giving details.
///
/// This is congregation-facing information: the church's own bank account, its
/// giving page, or its crypto wallet. It is not a developer donation surface.
/// Nothing here is ever sent anywhere by Chancel; the settings pane and the
/// projector are the only readers.
class GivingDetails {
  final GivingMethod method;

  /// Bank transfer fields. The default form is written for Nigerian NUBAN
  /// accounts: bank name, account name and a 10-digit account number. US
  /// accounts add an ACH routing number; international accounts use an IBAN
  /// and a SWIFT/BIC code.
  final BankRegion bankRegion;
  final String bankName;
  final String accountName;
  final String accountNumber;
  final String routingNumber;
  final String iban;
  final String swiftCode;

  /// The church's own giving page. Rendered as a locally drawn QR code.
  final String link;

  /// Crypto fields. [cryptoAsset] is the coin, [cryptoNetwork] is the chain or
  /// token standard (TRC20, ERC20, BEP20, Bitcoin…), and [cryptoAddress] is the
  /// wallet address shown to the congregation.
  final String cryptoAsset;
  final String cryptoNetwork;
  final String cryptoAddress;

  const GivingDetails({
    this.method = GivingMethod.bank,
    this.bankRegion = BankRegion.nigeria,
    this.bankName = '',
    this.accountName = '',
    this.accountNumber = '',
    this.routingNumber = '',
    this.iban = '',
    this.swiftCode = '',
    this.link = '',
    this.cryptoAsset = 'USDT',
    this.cryptoNetwork = 'TRC20',
    this.cryptoAddress = '',
  });

  /// Popular Nigerian banks, offered as typing suggestions. The bank field is
  /// free text so a church using a smaller bank or a microfinance account is
  /// not blocked by this list.
  static const List<String> nigerianBanks = [
    'Access Bank',
    'Zenith Bank',
    'First Bank of Nigeria',
    'United Bank for Africa (UBA)',
    'Guaranty Trust Bank (GTBank)',
    'Stanbic IBTC Bank',
    'Fidelity Bank',
    'Union Bank',
    'Sterling Bank',
    'Wema Bank',
    'Polaris Bank',
    'Ecobank Nigeria',
    'FCMB',
    'Keystone Bank',
    'Unity Bank',
    'Providus Bank',
    'Kuda Microfinance Bank',
    'Moniepoint Microfinance Bank',
    'OPay',
    'PalmPay',
  ];

  /// Networks offered for each coin. The right network matters: USDT sent on
  /// the wrong chain cannot be recovered by the church.
  static const Map<String, List<String>> cryptoNetworks = {
    'USDT': ['TRC20', 'ERC20', 'BEP20', 'Solana', 'Polygon'],
    'USDC': ['ERC20', 'BEP20', 'Solana', 'Polygon', 'Base'],
    'BTC': ['Bitcoin'],
    'ETH': ['Ethereum'],
    'BNB': ['BNB Smart Chain'],
    'SOL': ['Solana'],
    'XRP': ['XRP Ledger'],
    'LTC': ['Litecoin'],
    'DOGE': ['Dogecoin'],
    'TRX': ['Tron'],
  };

  static List<String> get cryptoAssets => cryptoNetworks.keys.toList();

  static String defaultCryptoNetwork(String asset) {
    final networks = cryptoNetworks[asset];
    if (networks == null || networks.isEmpty) return 'TRC20';
    return networks.first;
  }

  /// Groups a 10-digit NUBAN as `012 345 6789` for the slide and preview.
  static String formatAccountNumber(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 10) return value;
    return '${digits.substring(0, 3)} ${digits.substring(3, 6)} '
        '${digits.substring(6)}';
  }

  /// Groups an IBAN in fours, the way banks print it.
  static String formatIban(String value) {
    final clean = value.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final groups = <String>[];
    for (var i = 0; i < clean.length; i += 4) {
      groups.add(clean.substring(i, (i + 4).clamp(0, clean.length)));
    }
    return groups.join(' ');
  }

  /// Adds a scheme when someone pastes `church.org/give`, and leaves a full
  /// URL untouched.
  static String normalizeLink(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.hasScheme) return trimmed;
    return 'https://$trimmed';
  }

  /// A giving link is worth encoding only when it is a real web address. This
  /// keeps half-typed text out of the QR painter.
  static bool canEncodeLink(String value) {
    final normalized = normalizeLink(value);
    if (normalized.isEmpty || normalized.length > 1200) return false;
    final uri = Uri.tryParse(normalized);
    return uri != null &&
        uri.host.isNotEmpty &&
        (uri.isScheme('http') || uri.isScheme('https'));
  }

  String get cleanAccountNumber =>
      accountNumber.replaceAll(RegExp(r'[^0-9]'), '');

  String get cleanRoutingNumber =>
      routingNumber.replaceAll(RegExp(r'[^0-9]'), '');

  String get cleanIban =>
      iban.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();

  String get cleanSwiftCode =>
      swiftCode.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();

  bool get hasBankNameAndHolder =>
      bankName.trim().isNotEmpty && accountName.trim().isNotEmpty;

  bool get hasBankDetails {
    if (!hasBankNameAndHolder) return false;
    switch (bankRegion) {
      case BankRegion.nigeria:
        return cleanAccountNumber.length == 10;
      case BankRegion.unitedStates:
        final account = cleanAccountNumber;
        return cleanRoutingNumber.length == 9 &&
            account.length >= 4 &&
            account.length <= 17;
      case BankRegion.international:
        return cleanIban.length >= 15 &&
            cleanIban.length <= 34 &&
            (cleanSwiftCode.length == 8 || cleanSwiftCode.length == 11);
    }
  }

  bool get hasLink => canEncodeLink(link);

  bool get hasCryptoDetails =>
      cryptoAsset.trim().isNotEmpty &&
      cryptoNetwork.trim().isNotEmpty &&
      cryptoAddress.trim().isNotEmpty;

  /// Whether the selected method has enough information to fill the slide.
  bool get isReady => switch (method) {
    GivingMethod.bank => hasBankDetails,
    GivingMethod.link => hasLink,
    GivingMethod.crypto =>
      hasCryptoDetails && cryptoAddress.trim().length >= 20,
  };

  /// Whether any field in the selected method has been started. An untouched
  /// choice is allowed to stay empty so a church that does not use the slide
  /// is never blocked from saving other settings.
  bool get hasStarted => switch (method) {
    GivingMethod.bank =>
      bankName.trim().isNotEmpty ||
          accountName.trim().isNotEmpty ||
          accountNumber.trim().isNotEmpty ||
          routingNumber.trim().isNotEmpty ||
          iban.trim().isNotEmpty ||
          swiftCode.trim().isNotEmpty,
    GivingMethod.link => link.trim().isNotEmpty,
    GivingMethod.crypto =>
      cryptoAddress.trim().isNotEmpty ||
          cryptoAsset != 'USDT' ||
          cryptoNetwork != 'TRC20',
  };

  /// Human explanation for the first missing or malformed field, or null when
  /// the details are usable (or intentionally left blank).
  String? get validationError {
    switch (method) {
      case GivingMethod.bank:
        if (!hasStarted) return null;
        if (bankName.trim().isEmpty) {
          return 'Add the bank name for the transfer.';
        }
        if (accountName.trim().isEmpty) {
          return 'Add the account name exactly as the bank shows it.';
        }
        switch (bankRegion) {
          case BankRegion.nigeria:
            if (cleanAccountNumber.isEmpty) {
              return 'Add the 10-digit Nigerian account number.';
            }
            if (cleanAccountNumber.length != 10) {
              return 'Nigerian account numbers are 10 digits.';
            }
          case BankRegion.unitedStates:
            if (cleanRoutingNumber.isEmpty) {
              return 'Add the 9-digit ACH routing number.';
            }
            if (cleanRoutingNumber.length != 9) {
              return 'US routing numbers are 9 digits.';
            }
            if (cleanAccountNumber.isEmpty) {
              return 'Add the US bank account number.';
            }
            if (cleanAccountNumber.length < 4 ||
                cleanAccountNumber.length > 17) {
              return 'US account numbers are 4 to 17 digits.';
            }
          case BankRegion.international:
            if (cleanIban.isEmpty) {
              return 'Add the IBAN for the church account.';
            }
            if (cleanIban.length < 15 || cleanIban.length > 34) {
              return 'IBANs are 15 to 34 characters.';
            }
            if (cleanSwiftCode.isEmpty) {
              return 'Add the SWIFT / BIC code for the bank.';
            }
            if (cleanSwiftCode.length != 8 && cleanSwiftCode.length != 11) {
              return 'SWIFT / BIC codes are 8 or 11 characters.';
            }
        }
        return null;
      case GivingMethod.link:
        if (link.trim().isEmpty) return null;
        if (!canEncodeLink(link)) {
          return 'Use a full web address, for example '
              'https://your-church.org/give.';
        }
        return null;
      case GivingMethod.crypto:
        if (!hasStarted) return null;
        if (cryptoAsset.trim().isEmpty) return 'Choose the coin.';
        if (cryptoNetwork.trim().isEmpty) return 'Choose the network.';
        final address = cryptoAddress.trim();
        if (address.isEmpty) return 'Add the wallet address.';
        if (address.length < 20) {
          return 'That wallet address looks too short — check it again.';
        }
        if (address.length > 160) {
          return 'That wallet address is longer than expected.';
        }
        if (address.contains(RegExp(r'\s'))) {
          return 'Wallet addresses do not contain spaces.';
        }
        return null;
    }
  }

  /// Trims every field, strips spaces from the account number and adds a
  /// scheme to the link. Safe to call before saving.
  GivingDetails normalized() => GivingDetails(
    method: method,
    bankRegion: bankRegion,
    bankName: bankName.trim(),
    accountName: accountName.trim(),
    accountNumber: cleanAccountNumber,
    routingNumber: cleanRoutingNumber,
    iban: cleanIban,
    swiftCode: cleanSwiftCode,
    link: normalizeLink(link),
    cryptoAsset: cryptoAsset.trim(),
    cryptoNetwork: cryptoNetwork.trim(),
    cryptoAddress: cryptoAddress.trim(),
  );

  GivingDetails copyWith({
    GivingMethod? method,
    BankRegion? bankRegion,
    String? bankName,
    String? accountName,
    String? accountNumber,
    String? routingNumber,
    String? iban,
    String? swiftCode,
    String? link,
    String? cryptoAsset,
    String? cryptoNetwork,
    String? cryptoAddress,
  }) => GivingDetails(
    method: method ?? this.method,
    bankRegion: bankRegion ?? this.bankRegion,
    bankName: bankName ?? this.bankName,
    accountName: accountName ?? this.accountName,
    accountNumber: accountNumber ?? this.accountNumber,
    routingNumber: routingNumber ?? this.routingNumber,
    iban: iban ?? this.iban,
    swiftCode: swiftCode ?? this.swiftCode,
    link: link ?? this.link,
    cryptoAsset: cryptoAsset ?? this.cryptoAsset,
    cryptoNetwork: cryptoNetwork ?? this.cryptoNetwork,
    cryptoAddress: cryptoAddress ?? this.cryptoAddress,
  );

  Map<String, dynamic> toJson() => {
    'version': 2,
    'method': method.value,
    'bankRegion': bankRegion.value,
    'bankName': bankName,
    'accountName': accountName,
    'accountNumber': accountNumber,
    'routingNumber': routingNumber,
    'iban': iban,
    'swiftCode': swiftCode,
    'link': link,
    'cryptoAsset': cryptoAsset,
    'cryptoNetwork': cryptoNetwork,
    'cryptoAddress': cryptoAddress,
  };

  factory GivingDetails.fromJson(Map<String, dynamic> json) {
    final asset = (json['cryptoAsset'] as String? ?? 'USDT').trim();
    final network = (json['cryptoNetwork'] as String? ?? '').trim();
    return GivingDetails(
      method: GivingMethod.fromValue(json['method']),
      bankRegion: BankRegion.fromValue(json['bankRegion']),
      bankName: json['bankName'] as String? ?? '',
      accountName: json['accountName'] as String? ?? '',
      accountNumber: json['accountNumber'] as String? ?? '',
      routingNumber: json['routingNumber'] as String? ?? '',
      iban: json['iban'] as String? ?? '',
      swiftCode: json['swiftCode'] as String? ?? '',
      link: json['link'] as String? ?? '',
      cryptoAsset: asset.isEmpty ? 'USDT' : asset,
      cryptoNetwork: network.isEmpty ? defaultCryptoNetwork(asset) : network,
      cryptoAddress: json['cryptoAddress'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GivingDetails &&
          other.method == method &&
          other.bankRegion == bankRegion &&
          other.bankName == bankName &&
          other.accountName == accountName &&
          other.accountNumber == accountNumber &&
          other.routingNumber == routingNumber &&
          other.iban == iban &&
          other.swiftCode == swiftCode &&
          other.link == link &&
          other.cryptoAsset == cryptoAsset &&
          other.cryptoNetwork == cryptoNetwork &&
          other.cryptoAddress == cryptoAddress;

  @override
  int get hashCode => Object.hash(
    method,
    bankRegion,
    bankName,
    accountName,
    accountNumber,
    routingNumber,
    iban,
    swiftCode,
    link,
    cryptoAsset,
    cryptoNetwork,
    cryptoAddress,
  );
}
