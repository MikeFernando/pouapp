/// One freight request for the Apiaí–Curitiba route.
class FreightRequest {
  const FreightRequest({
    required this.direction,
    required this.itemType,
    required this.description,
    required this.desiredDate,
  });

  final FreightDirection direction;
  final FreightItemType itemType;
  final String description;
  final DateTime desiredDate;
}

enum FreightDirection { toCuritiba, toApiai }

enum FreightItemType { furniture, appliance, boxes, parcel }
