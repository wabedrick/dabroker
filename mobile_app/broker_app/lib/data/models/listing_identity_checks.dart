class ListingIdentityChecks {
  const ListingIdentityChecks({required this.identityVerified, required this.organizationVerified, this.physicallyInspected = false});
  final bool physicallyInspected;
  final bool identityVerified;
  final bool organizationVerified;

  factory ListingIdentityChecks.fromJson(Map<String, dynamic> json) => ListingIdentityChecks(
    identityVerified: json['identity_verified'] == true,
    physicallyInspected: json['physically_inspected'] == true,
    organizationVerified: json['organization_verified'] == true,
  );

  Map<String, dynamic> toJson() => {
    'identity_verified': identityVerified,
    'physically_inspected': physicallyInspected,
    'organization_verified': organizationVerified,
  };
}
