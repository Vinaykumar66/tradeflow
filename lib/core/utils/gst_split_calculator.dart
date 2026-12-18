const List<String> kIndianUnionTerritories = [
  'Chandigarh',
  'Andaman and Nicobar Islands',
  'Dadra and Nagar Haveli and Daman and Diu',
  'Lakshadweep',
  'Delhi',
  'Jammu and Kashmir',
  'Ladakh',
  'Puducherry',
];

class GstSplit {
  final int cgst, sgst, igst, ugst;
  const GstSplit({this.cgst = 0, this.sgst = 0, this.igst = 0, this.ugst = 0});
  int get total => cgst + sgst + igst + ugst;
}

class GstSplitCalculator {
  static GstSplit split({
    required String? sellerState,
    required String? buyerState,
    required int totalTaxPaise,
  }) {
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // [kept from before] if (sellerState == null || buyerState == null) {
    // ↑↑ [kept from before] end
    // Missing or blank state on either side -> IGST (safe default).
    // Walk-in sales never reach here blank: the invoice screen passes the
    // business's own state as the buyer state (G-09).
    if (sellerState == null ||
        buyerState == null ||
        sellerState.trim().isEmpty ||
        buyerState.trim().isEmpty) {
      return GstSplit(igst: totalTaxPaise);
    }
    final sameState =
        sellerState.trim().toLowerCase() == buyerState.trim().toLowerCase();

    if (!sameState) {
      return GstSplit(igst: totalTaxPaise);
    }
    final half = totalTaxPaise ~/ 2;
    final remainder = totalTaxPaise - half;

    final isUnionTerritory = kIndianUnionTerritories
        .any((ut) => ut.toLowerCase() == sellerState.trim().toLowerCase());

    return isUnionTerritory
        ? GstSplit(cgst: remainder, ugst: half)
        : GstSplit(cgst: remainder, sgst: half);
  }
}
