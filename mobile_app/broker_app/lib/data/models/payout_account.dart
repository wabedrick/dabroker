/// Where a host is paid. The server returns only the end of the number.
class PayoutAccount {
  const PayoutAccount({
    required this.method,
    required this.provider,
    required this.accountName,
    required this.accountNumber,
  });

  factory PayoutAccount.fromJson(Map<String, dynamic> json) => PayoutAccount(
    method: json['method'] as String,
    provider: json['provider'] as String,
    accountName: json['account_name'] as String,
    accountNumber: json['account_number'] as String,
  );

  static const mobileMoney = 'mobile_money', bank = 'bank';

  final String method, provider, accountName, accountNumber;

  Map<String, dynamic> toJson() => {
    'method': method,
    'provider': provider,
    'account_name': accountName,
    'account_number': accountNumber,
  };
}
