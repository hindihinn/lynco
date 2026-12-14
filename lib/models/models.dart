import 'dart:typed_data';

class ProductVariant {
  final String id;
  final String productId;
  final String colorName;
  final String colorHex;
  final String sizeLabel;
  int stockFloor1;
  int stockFloor2;
  final String? skuVariant;

  ProductVariant({
    required this.id,
    required this.productId,
    required this.colorName,
    required this.colorHex,
    required this.sizeLabel,
    required this.stockFloor1,
    required this.stockFloor2,
    this.skuVariant,
  });

  int stockForFloor(String floor) {
    if (floor == 'Lantai 1') return stockFloor1;
    if (floor == 'Lantai 2') return stockFloor2;
    return stockFloor1 + stockFloor2;
  }

  int get totalStock => stockFloor1 + stockFloor2;

  String get label => '$colorName • $sizeLabel';

  factory ProductVariant.fromJson(Map<String, dynamic> json) {
    return ProductVariant(
      id: json['id'].toString(),
      productId: json['product_id'].toString(),
      colorName: json['color_name'] ?? 'Default',
      colorHex: json['color_hex'] ?? '#3A2A20',
      sizeLabel: json['size_label'] ?? 'All Size',
      stockFloor1: (json['stock_floor1'] as num?)?.toInt() ?? 0,
      stockFloor2: (json['stock_floor2'] as num?)?.toInt() ?? 0,
      skuVariant: json['sku_variant']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'product_id': productId,
        'color_name': colorName,
        'color_hex': colorHex,
        'size_label': sizeLabel,
        'stock_floor1': stockFloor1,
        'stock_floor2': stockFloor2,
        'sku_variant': skuVariant,
      };
}

class Product {
  final String id;
  final String sku;
  final String name;
  final String category; // Fashion, Bags, Shoes
  final double price; // Harga awal / normal
  final double? discountPrice; // Harga diskon (null atau >= price berarti normal)
  final double costPrice;
  final String? imageUrl;
  final Uint8List? localImageBytes;
  final String? badge; // Best Seller, New Arrival, Limited
  final String? description;
  final List<ProductVariant> variants;

  Product({
    required this.id,
    required this.sku,
    required this.name,
    required this.category,
    required this.price,
    this.discountPrice,
    required this.costPrice,
    this.imageUrl,
    this.localImageBytes,
    this.badge,
    this.description,
    required this.variants,
  });

  bool get hasDiscount =>
      discountPrice != null && discountPrice! > 0 && discountPrice! < price;

  double get effectivePrice => hasDiscount ? discountPrice! : price;

  double get productDiscountAmount =>
      hasDiscount ? (price - discountPrice!) : 0;

  double get discountPercent =>
      hasDiscount && price > 0 ? ((price - discountPrice!) / price) * 100 : 0;

  int totalStockForFloor(String floor) {
    return variants.fold(0, (sum, v) => sum + v.stockForFloor(floor));
  }

  int get totalStock => variants.fold(0, (sum, v) => sum + v.totalStock);

  double get marginPercent => effectivePrice > 0
      ? ((effectivePrice - costPrice) / effectivePrice) * 100
      : 0;

  Product copyWith({
    String? sku,
    String? name,
    String? category,
    double? price,
    double? discountPrice,
    bool clearDiscountPrice = false,
    double? costPrice,
    String? imageUrl,
    Uint8List? localImageBytes,
    String? badge,
    String? description,
    List<ProductVariant>? variants,
  }) {
    return Product(
      id: id,
      sku: sku ?? this.sku,
      name: name ?? this.name,
      category: category ?? this.category,
      price: price ?? this.price,
      discountPrice:
          clearDiscountPrice ? null : (discountPrice ?? this.discountPrice),
      costPrice: costPrice ?? this.costPrice,
      imageUrl: imageUrl ?? this.imageUrl,
      localImageBytes: localImageBytes ?? this.localImageBytes,
      badge: badge ?? this.badge,
      description: description ?? this.description,
      variants: variants ?? this.variants,
    );
  }

  List<Map<String, String>> get uniqueColors {
    final seen = <String>{};
    final result = <Map<String, String>>[];
    for (final v in variants) {
      if (seen.add(v.colorName)) {
        result.add({'name': v.colorName, 'hex': v.colorHex});
      }
    }
    return result;
  }

  List<String> get uniqueSizes {
    final seen = <String>{};
    final result = <String>[];
    for (final v in variants) {
      if (seen.add(v.sizeLabel)) {
        result.add(v.sizeLabel);
      }
    }
    return result;
  }

  factory Product.fromJson(Map<String, dynamic> json) {
    final rawVariants = (json['product_variants'] as List?) ?? [];
    final rawDisc = (json['discount_price'] as num?)?.toDouble();
    final basePrice = (json['price'] as num?)?.toDouble() ?? 0;
    return Product(
      id: json['id'].toString(),
      sku: json['sku'] ?? '',
      name: json['name'] ?? '',
      category: json['category'] ?? 'Fashion',
      price: basePrice,
      discountPrice:
          (rawDisc != null && rawDisc > 0 && rawDisc < basePrice)
              ? rawDisc
              : null,
      costPrice: (json['cost_price'] as num?)?.toDouble() ?? 0,
      imageUrl: json['image_url']?.toString(),
      badge: json['badge']?.toString(),
      description: json['description']?.toString(),
      variants: rawVariants
          .map((e) => ProductVariant.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class CartItem {
  final Product product;
  final ProductVariant variant;
  int qty;
  final String? note;

  CartItem({
    required this.product,
    required this.variant,
    this.qty = 1,
    this.note,
  });

  double get originalLineTotal => product.price * qty;
  double get productDiscountTotal => product.productDiscountAmount * qty;
  double get lineTotal => product.effectivePrice * qty;
}

class HeldOrder {
  final String id;
  final String label;
  final DateTime heldAt;
  final List<CartItem> items;
  final String? memberId;
  final String? voucherCode;

  HeldOrder({
    required this.id,
    required this.label,
    required this.heldAt,
    required this.items,
    this.memberId,
    this.voucherCode,
  });
}

class Member {
  final String id;
  final String name;
  final String phone;
  final String? email;
  final String tier; // Classic, Gold VIP, Platinum VIP
  final double discountPercent;
  int points;
  double totalSpent;
  final String? preferences;

  Member({
    required this.id,
    required this.name,
    required this.phone,
    this.email,
    required this.tier,
    required this.discountPercent,
    this.points = 0,
    this.totalSpent = 0,
    this.preferences,
  });

  factory Member.fromJson(Map<String, dynamic> json) => Member(
        id: json['id'].toString(),
        name: json['name'] ?? '',
        phone: json['phone'] ?? '',
        email: json['email']?.toString(),
        tier: json['tier'] ?? 'Classic',
        discountPercent: (json['discount_percent'] as num?)?.toDouble() ?? 5,
        points: (json['points'] as num?)?.toInt() ?? 0,
        totalSpent: (json['total_spent'] as num?)?.toDouble() ?? 0,
        preferences: json['preferences']?.toString(),
      );
}

class Voucher {
  final String id;
  final String code;
  final String title;
  final String discountType; // percent, fixed
  final double discountValue;
  final double minPurchase;
  bool isActive;

  Voucher({
    required this.id,
    required this.code,
    required this.title,
    required this.discountType,
    required this.discountValue,
    this.minPurchase = 0,
    this.isActive = true,
  });

  factory Voucher.fromJson(Map<String, dynamic> json) => Voucher(
        id: json['id'].toString(),
        code: json['code'] ?? '',
        title: json['title'] ?? '',
        discountType: json['discount_type'] ?? 'percent',
        discountValue: (json['discount_value'] as num?)?.toDouble() ?? 0,
        minPurchase: (json['min_purchase'] as num?)?.toDouble() ?? 0,
        isActive: (json['is_active'] as bool?) ?? true,
      );
}

class TransactionItemRecord {
  final String productId;
  final String variantId;
  final String sku;
  final String productName;
  final String category;
  final String colorName;
  final String sizeLabel;
  final int qty;
  final double unitPrice;
  final double costPrice;
  final double discountAmount;
  final String? note;

  TransactionItemRecord({
    required this.productId,
    required this.variantId,
    this.sku = '',
    required this.productName,
    this.category = 'Fashion',
    required this.colorName,
    required this.sizeLabel,
    required this.qty,
    required this.unitPrice,
    required this.costPrice,
    this.discountAmount = 0,
    this.note,
  });

  double get lineTotal => unitPrice * qty;
  double get netTotal => (lineTotal - discountAmount).clamp(0, double.infinity);
  double get lineCost => costPrice * qty;

  factory TransactionItemRecord.fromJson(Map<String, dynamic> json) =>
      TransactionItemRecord(
        productId: (json['product_id'] ?? '').toString(),
        variantId: (json['variant_id'] ?? '').toString(),
        sku: (json['sku'] ?? '').toString(),
        productName: json['product_name'] ?? '',
        category: (json['category'] ?? 'Fashion').toString(),
        colorName: json['color_name'] ?? '',
        sizeLabel: json['size_label'] ?? '',
        qty: (json['qty'] as num?)?.toInt() ?? 1,
        unitPrice: (json['unit_price'] as num?)?.toDouble() ?? 0,
        costPrice: (json['cost_price'] as num?)?.toDouble() ?? 0,
        discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
        note: json['note']?.toString(),
      );
}

/// Rincian metode pembayaran saat Split Payment (mis. Separuh Tunai + Separuh QRIS)
class PaymentSplit {
  final String method; // Tunai, QRIS, Kartu EDC, Transfer Bank
  final double amount;

  const PaymentSplit({required this.method, required this.amount});

  factory PaymentSplit.fromJson(Map<String, dynamic> json) => PaymentSplit(
        method: json['method']?.toString() ?? 'Tunai',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'method': method,
        'amount': amount,
      };
}

class TransactionRecord {
  final String id;
  final String invoiceNo;
  final String floor;
  final String cashierName;
  final String? memberId;
  final String memberName;
  final double subtotal; // Harga awal sebelum seluruh diskon
  final double productDiscount; // Diskon langsung pada harga produk / hangtag
  final double memberDiscount;
  final String? voucherCode;
  final double voucherDiscount;
  final double taxAmount;
  final double totalAmount;
  final String paymentMethod;
  final List<PaymentSplit> paymentSplits;
  final double cashReceived;
  final double changeAmount;
  String status; // Selesai, Retur, Void
  String? returnSupervisorName; // Nama Supervisor/Manager/Admin pemberi PIN retur
  String? returnReason;
  DateTime? returnedAt;
  final DateTime createdAt;
  final List<TransactionItemRecord> items;

  TransactionRecord({
    required this.id,
    required this.invoiceNo,
    required this.floor,
    required this.cashierName,
    this.memberId,
    required this.memberName,
    required this.subtotal,
    this.productDiscount = 0,
    required this.memberDiscount,
    this.voucherCode,
    required this.voucherDiscount,
    required this.taxAmount,
    required this.totalAmount,
    required this.paymentMethod,
    this.paymentSplits = const [],
    required this.cashReceived,
    required this.changeAmount,
    required this.status,
    this.returnSupervisorName,
    this.returnReason,
    this.returnedAt,
    required this.createdAt,
    required this.items,
  });

  double get totalDiscount =>
      productDiscount + memberDiscount + voucherDiscount;
  double get netBeforeTax => (subtotal - totalDiscount).clamp(0, double.infinity);
  double get totalCost => items.fold(0, (s, i) => s + i.lineCost);
  bool get isSplitPayment => paymentSplits.length >= 2;

  /// Memecah pembayaran menjadi per metode bayar (mendukung Split Payment secara akurat,
  /// termasuk mengurangi porsi Tunai dengan kembalian bila uang tunai lebih dari sisa tagihan)
  Map<String, double> get paymentBreakdown {
    if (paymentSplits.isNotEmpty) {
      final map = <String, double>{};
      for (final sp in paymentSplits) {
        final key = (sp.method == 'Debit/EDC' || sp.method == 'Kartu EDC')
            ? 'Kartu EDC'
            : sp.method;
        map[key] = (map[key] ?? 0) + sp.amount;
      }
      if (changeAmount > 0) {
        if (map.containsKey('Tunai')) {
          map['Tunai'] =
              (map['Tunai']! - changeAmount).clamp(0.0, double.infinity);
        } else {
          final sum = map.values.fold<double>(0, (s, v) => s + v);
          if (sum > totalAmount && sum > 0) {
            final scale = totalAmount / sum;
            map.updateAll((_, v) => v * scale);
          }
        }
      }
      return map;
    }
    final key = (paymentMethod == 'Debit/EDC' || paymentMethod == 'Kartu EDC')
        ? 'Kartu EDC'
        : paymentMethod;
    return {key: totalAmount};
  }

  double get cashPortion => paymentBreakdown['Tunai'] ?? 0;

  factory TransactionRecord.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['transaction_items'] as List?) ?? [];
    final rawSplits = (json['payment_splits'] as List?) ?? [];
    return TransactionRecord(
      id: json['id'].toString(),
      invoiceNo: json['invoice_no'] ?? '',
      floor: json['floor'] ?? 'Lantai 1',
      cashierName: json['cashier_name'] ?? 'Alya Putri',
      memberId: json['member_id']?.toString(),
      memberName: json['member_name'] ?? 'Pelanggan Umum (Walk-In)',
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0,
      productDiscount: (json['product_discount'] as num?)?.toDouble() ?? 0,
      memberDiscount: (json['member_discount'] as num?)?.toDouble() ?? 0,
      voucherCode: json['voucher_code']?.toString(),
      voucherDiscount: (json['voucher_discount'] as num?)?.toDouble() ?? 0,
      taxAmount: (json['tax_amount'] as num?)?.toDouble() ?? 0,
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0,
      paymentMethod: json['payment_method'] ?? 'QRIS',
      paymentSplits: rawSplits
          .map((e) => PaymentSplit.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      cashReceived: (json['cash_received'] as num?)?.toDouble() ?? 0,
      changeAmount: (json['change_amount'] as num?)?.toDouble() ?? 0,
      status: json['status'] ?? 'Selesai',
      returnSupervisorName: json['return_supervisor_name']?.toString(),
      returnReason: json['return_reason']?.toString(),
      returnedAt: DateTime.tryParse(json['returned_at']?.toString() ?? ''),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      items: rawItems
          .map((e) =>
              TransactionItemRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class StockMutation {
  final String id;
  final String productName;
  final String variantLabel;
  final String floor;
  final String mutationType;
  final int qtyChange;
  final int stockBefore;
  final int stockAfter;
  final String note;
  final String actorName;
  final DateTime createdAt;

  StockMutation({
    required this.id,
    required this.productName,
    required this.variantLabel,
    required this.floor,
    required this.mutationType,
    required this.qtyChange,
    required this.stockBefore,
    required this.stockAfter,
    required this.note,
    required this.actorName,
    required this.createdAt,
  });

  factory StockMutation.fromJson(Map<String, dynamic> json) => StockMutation(
        id: json['id'].toString(),
        productName: json['product_name'] ?? '',
        variantLabel: json['variant_label'] ?? '',
        floor: json['floor'] ?? 'Lantai 1',
        mutationType: json['mutation_type'] ?? 'Stok Masuk',
        qtyChange: (json['qty_change'] as num?)?.toInt() ?? 0,
        stockBefore: (json['stock_before'] as num?)?.toInt() ?? 0,
        stockAfter: (json['stock_after'] as num?)?.toInt() ?? 0,
        note: json['note'] ?? '',
        actorName: json['actor_name'] ?? 'Alya Putri',
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
            DateTime.now(),
      );
}

class CashExpense {
  final String id;
  final String receiptNo; // e.g. PC-261208-01
  final String title;
  final String category;
  final double amount;
  final String source; // Kas Tunai, Kas Laci, Rekening BCA
  final String note;
  final DateTime createdAt;

  CashExpense({
    required this.id,
    this.receiptNo = '',
    required this.title,
    required this.category,
    required this.amount,
    required this.source,
    required this.note,
    required this.createdAt,
  });

  bool get isCashDrawer =>
      source.toLowerCase().contains('kas') ||
      source.toLowerCase().contains('tunai');

  factory CashExpense.fromJson(Map<String, dynamic> json) => CashExpense(
        id: json['id'].toString(),
        receiptNo: (json['receipt_no'] ?? '').toString(),
        title: json['title'] ?? '',
        category: json['category'] ?? 'Operasional',
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        source: json['source'] ?? 'Kas Tunai',
        note: json['note'] ?? '',
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
            DateTime.now(),
      );
}

/// Laporan Penutupan Kasir Harian (Daily Cashier Closing Report)
/// Mengikuti struktur resmi Laporan_Keuangan_Kasir_Ly_and_Co.xlsx
class DailyClosingReport {
  final String id;
  final String documentNo; // LKH-LYCO-20261208-01
  final DateTime reportDate;
  final String floor;
  final String shiftName;
  final String cashierName;
  final String supervisorName;
  final double openingFloat;
  final double grossSales;
  final double totalDiscount;
  final double netSales;
  final double cashSales;
  final double cashExpenses;
  final double expectedCash;
  final Map<int, int> denominations; // {100000: qty, 50000: qty, ...}
  final double actualCash;
  final double cashDifference;
  final String reconciliationStatus; // BALANCE (SESUAI), LEBIH (OVER), KURANG (SHORT)
  final double depositToOwner;
  final String cashierNotes;
  final DateTime createdAt;

  DailyClosingReport({
    required this.id,
    required this.documentNo,
    required this.reportDate,
    required this.floor,
    required this.shiftName,
    required this.cashierName,
    required this.supervisorName,
    required this.openingFloat,
    required this.grossSales,
    required this.totalDiscount,
    required this.netSales,
    required this.cashSales,
    required this.cashExpenses,
    required this.expectedCash,
    required this.denominations,
    required this.actualCash,
    required this.cashDifference,
    required this.reconciliationStatus,
    required this.depositToOwner,
    required this.cashierNotes,
    required this.createdAt,
  });

  static const List<int> standardDenominations = [
    100000,
    50000,
    20000,
    10000,
    5000,
    2000,
    1000,
  ];

  static String computeStatus(double diff) {
    if (diff.round() == 0) return 'BALANCE (SESUAI)';
    if (diff > 0) return 'LEBIH (OVER)';
    return 'KURANG (SHORT)';
  }

  factory DailyClosingReport.fromJson(Map<String, dynamic> json) {
    final rawDenom = (json['denominations'] as Map?) ?? {};
    final parsedDenom = <int, int>{};
    for (final d in standardDenominations) {
      final v = rawDenom[d.toString()] ?? rawDenom[d];
      parsedDenom[d] = (v as num?)?.toInt() ?? 0;
    }
    return DailyClosingReport(
      id: json['id'].toString(),
      documentNo: json['document_no'] ?? '',
      reportDate: DateTime.tryParse(json['report_date']?.toString() ?? '') ??
          DateTime.now(),
      floor: json['floor'] ?? 'Semua',
      shiftName: json['shift_name'] ?? 'Full Day (10.00 - 21.00)',
      cashierName: json['cashier_name'] ?? 'Alya Putri',
      supervisorName: json['supervisor_name'] ?? 'Dewi Lestari',
      openingFloat: (json['opening_float'] as num?)?.toDouble() ?? 1000000,
      grossSales: (json['gross_sales'] as num?)?.toDouble() ?? 0,
      totalDiscount: (json['total_discount'] as num?)?.toDouble() ?? 0,
      netSales: (json['net_sales'] as num?)?.toDouble() ?? 0,
      cashSales: (json['cash_sales'] as num?)?.toDouble() ?? 0,
      cashExpenses: (json['cash_expenses'] as num?)?.toDouble() ?? 0,
      expectedCash: (json['expected_cash'] as num?)?.toDouble() ?? 0,
      denominations: parsedDenom,
      actualCash: (json['actual_cash'] as num?)?.toDouble() ?? 0,
      cashDifference: (json['cash_difference'] as num?)?.toDouble() ?? 0,
      reconciliationStatus:
          json['reconciliation_status'] ?? 'BALANCE (SESUAI)',
      depositToOwner: (json['deposit_to_owner'] as num?)?.toDouble() ?? 0,
      cashierNotes: json['cashier_notes'] ?? '',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'document_no': documentNo,
        'report_date': reportDate.toIso8601String().split('T').first,
        'floor': floor,
        'shift_name': shiftName,
        'cashier_name': cashierName,
        'supervisor_name': supervisorName,
        'opening_float': openingFloat,
        'gross_sales': grossSales,
        'total_discount': totalDiscount,
        'net_sales': netSales,
        'cash_sales': cashSales,
        'cash_expenses': cashExpenses,
        'expected_cash': expectedCash,
        'denominations':
            denominations.map((k, v) => MapEntry(k.toString(), v)),
        'actual_cash': actualCash,
        'cash_difference': cashDifference,
        'reconciliation_status': reconciliationStatus,
        'deposit_to_owner': depositToOwner,
        'cashier_notes': cashierNotes,
      };
}

class StoreSettings {
  String storeName;
  String tagline;
  String address;
  String instagram;
  String phone;
  String csContact; // Kontak Toko / WhatsApp CS untuk Struk Pembelian
  double taxRate;
  String supervisorPin;
  String defaultSupervisor;
  String ownerName;
  double defaultOpeningFloat;
  String receiptFooter;
  String? logoUrl;
  Uint8List? logoBytes;

  StoreSettings({
    this.storeName = 'Ly & Co.',
    this.tagline = 'FASHION • BAGS • SHOES',
    this.address = 'Jl. A. Yani KM 4.5, Banjarmasin',
    this.instagram = '@lyandco.official',
    this.phone = '(0511) 325-8890',
    this.csContact = '0811-5000-2026 (WhatsApp CS)',
    this.taxRate = 11,
    this.supervisorPin = '1234',
    this.defaultSupervisor = 'Dewi Lestari',
    this.ownerName = 'Owner Ly & Co. Boutique',
    this.defaultOpeningFloat = 1000000,
    this.receiptFooter =
        'Terima kasih telah berbelanja di Ly & Co. Penukaran ukuran maks. 3 hari dengan hangtag utuh.',
    this.logoUrl,
    this.logoBytes,
  });

  factory StoreSettings.fromJson(Map<String, dynamic> json) => StoreSettings(
        storeName: json['store_name'] ?? 'Ly & Co.',
        tagline: json['tagline'] ?? 'FASHION • BAGS • SHOES',
        address: json['address'] ?? 'Jl. A. Yani KM 4.5, Banjarmasin',
        instagram: json['instagram'] ?? '@lyandco.official',
        phone: json['phone'] ?? '(0511) 325-8890',
        csContact:
            (json['cs_contact']?.toString().trim().isNotEmpty ?? false)
                ? json['cs_contact'].toString()
                : (json['phone']?.toString() ?? '0811-5000-2026 (WhatsApp CS)'),
        taxRate: (json['tax_rate'] as num?)?.toDouble() ?? 11,
        supervisorPin: json['supervisor_pin'] ?? '1234',
        defaultSupervisor: json['default_supervisor'] ?? 'Dewi Lestari',
        ownerName: json['owner_name'] ?? 'Owner Ly & Co. Boutique',
        defaultOpeningFloat:
            (json['default_opening_float'] as num?)?.toDouble() ?? 1000000,
        receiptFooter: json['receipt_footer'] ?? '',
        logoUrl: json['logo_url']?.toString(),
      );
}

/// Konstanta & normalisasi Role Butik: Admin, Manager, Kasir
/// (Kompatibel mundur dengan data lama Owner -> Admin, Supervisor -> Manager)
class StaffRoles {
  static const String admin = 'Admin';
  static const String manager = 'Manager';
  static const String kasir = 'Kasir';

  static const List<String> all = [admin, manager, kasir];

  static String normalize(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean == 'admin' || clean == 'owner') return admin;
    if (clean == 'manager' || clean == 'supervisor' || clean == 'spv') {
      return manager;
    }
    return kasir;
  }

  static String description(String role) {
    return switch (normalize(role)) {
      admin =>
        'Akses Penuh: POS, Stok & Katalog, Promo, Laba Rugi (P&L), Manajemen User & Role, Monitoring DB & Pengaturan Toko.',
      manager =>
        'Kepala Toko: POS, Otorisasi Retur/Void, Kelola Katalog & Promo, Laba Rugi (P&L), Kelola Kasir & Monitoring DB.',
      _ =>
        'Operasional Depan: Kasir POS, Cek & Opname Stok Baju/Tas/Sepatu, Transfer Lantai, Member VIP, Petty Cash & Tutup Kasir.',
    };
  }
}

/// Konfigurasi Matriks Hak Akses per Role (dapat diatur Admin di menu Manajemen Role)
class RolePermissionConfig {
  final String role;
  bool canPos;
  bool canCheckStock; // Cek stok baju/tas/sepatu, opname, restock & transfer lantai
  bool canViewCatalog; // Lihat katalog & cetak hangtag
  bool canManageProducts; // Tambah produk master & lihat HPP/margin
  bool canManageMembers;
  bool canManageVouchers;
  bool canManageCashbook;
  bool canDailyClosing;
  bool canViewProfitLoss;
  bool canAuthorizeReturVoid;
  bool canViewDbMonitoring;
  bool canManageUsers;
  bool canManageStoreSettings;

  RolePermissionConfig({
    required this.role,
    required this.canPos,
    required this.canCheckStock,
    required this.canViewCatalog,
    required this.canManageProducts,
    required this.canManageMembers,
    required this.canManageVouchers,
    required this.canManageCashbook,
    required this.canDailyClosing,
    required this.canViewProfitLoss,
    required this.canAuthorizeReturVoid,
    required this.canViewDbMonitoring,
    required this.canManageUsers,
    required this.canManageStoreSettings,
  });

  factory RolePermissionConfig.defaultsFor(String role) {
    return switch (StaffRoles.normalize(role)) {
      StaffRoles.admin => RolePermissionConfig(
          role: StaffRoles.admin,
          canPos: true,
          canCheckStock: true,
          canViewCatalog: true,
          canManageProducts: true,
          canManageMembers: true,
          canManageVouchers: true,
          canManageCashbook: true,
          canDailyClosing: true,
          canViewProfitLoss: true,
          canAuthorizeReturVoid: true,
          canViewDbMonitoring: true,
          canManageUsers: true,
          canManageStoreSettings: true,
        ),
      StaffRoles.manager => RolePermissionConfig(
          role: StaffRoles.manager,
          canPos: true,
          canCheckStock: true,
          canViewCatalog: true,
          canManageProducts: true,
          canManageMembers: true,
          canManageVouchers: true,
          canManageCashbook: true,
          canDailyClosing: true,
          canViewProfitLoss: true,
          canAuthorizeReturVoid: true,
          canViewDbMonitoring: true,
          canManageUsers: true,
          canManageStoreSettings: false,
        ),
      _ => RolePermissionConfig(
          role: StaffRoles.kasir,
          canPos: true,
          canCheckStock: true, // Kasir aktif memastikan stok baju, tas & sepatu
          canViewCatalog: true,
          canManageProducts: false,
          canManageMembers: true,
          canManageVouchers: false,
          canManageCashbook: true,
          canDailyClosing: true,
          canViewProfitLoss: false,
          canAuthorizeReturVoid: false,
          canViewDbMonitoring: false,
          canManageUsers: false,
          canManageStoreSettings: false,
        ),
    };
  }

  Map<String, dynamic> toJson() => {
        'role': role,
        'canPos': canPos,
        'canCheckStock': canCheckStock,
        'canViewCatalog': canViewCatalog,
        'canManageProducts': canManageProducts,
        'canManageMembers': canManageMembers,
        'canManageVouchers': canManageVouchers,
        'canManageCashbook': canManageCashbook,
        'canDailyClosing': canDailyClosing,
        'canViewProfitLoss': canViewProfitLoss,
        'canAuthorizeReturVoid': canAuthorizeReturVoid,
        'canViewDbMonitoring': canViewDbMonitoring,
        'canManageUsers': canManageUsers,
        'canManageStoreSettings': canManageStoreSettings,
      };

  factory RolePermissionConfig.fromJson(Map<String, dynamic> json) {
    final role = StaffRoles.normalize(json['role']?.toString() ?? 'Kasir');
    final def = RolePermissionConfig.defaultsFor(role);
    bool b(String key, bool fallback) =>
        json[key] is bool ? json[key] as bool : fallback;
    return RolePermissionConfig(
      role: role,
      canPos: b('canPos', def.canPos),
      canCheckStock: b('canCheckStock', def.canCheckStock),
      canViewCatalog: b('canViewCatalog', def.canViewCatalog),
      canManageProducts: b('canManageProducts', def.canManageProducts),
      canManageMembers: b('canManageMembers', def.canManageMembers),
      canManageVouchers: b('canManageVouchers', def.canManageVouchers),
      canManageCashbook: b('canManageCashbook', def.canManageCashbook),
      canDailyClosing: b('canDailyClosing', def.canDailyClosing),
      canViewProfitLoss: b('canViewProfitLoss', def.canViewProfitLoss),
      canAuthorizeReturVoid:
          b('canAuthorizeReturVoid', def.canAuthorizeReturVoid),
      canViewDbMonitoring: b('canViewDbMonitoring', def.canViewDbMonitoring),
      canManageUsers: b('canManageUsers', def.canManageUsers),
      canManageStoreSettings:
          b('canManageStoreSettings', def.canManageStoreSettings),
    );
  }
}

/// Model Pengguna / Staff Toko (Admin, Manager, Kasir)
class StaffUser {
  final String id;
  final String name;
  final String username;
  final String role; // Admin, Manager, Kasir
  final String floorAssignment; // Lantai 1, Lantai 2, Semua Lantai
  final String password; // Password login akun
  final String pinCode; // Opsional untuk otorisasi Retur/Void Manager & Admin
  final String phone;
  bool isActive;
  final DateTime createdAt;

  StaffUser({
    required this.id,
    required this.name,
    required this.username,
    required String role,
    this.floorAssignment = 'Lantai 1',
    this.password = 'lyco1234',
    this.pinCode = '1234',
    this.phone = '',
    this.isActive = true,
    required this.createdAt,
  }) : role = StaffRoles.normalize(role);

  String get normalizedRole => StaffRoles.normalize(role);
  bool get isAdmin => normalizedRole == StaffRoles.admin;
  bool get isManager => normalizedRole == StaffRoles.manager;
  bool get isKasir => normalizedRole == StaffRoles.kasir;
  bool get canAuthorizeSupervisor => isAdmin || isManager;

  factory StaffUser.fromJson(Map<String, dynamic> json) {
    final rawPass = (json['password']?.toString() ?? '').trim();
    final rawPin = (json['pin_code']?.toString() ?? '').trim();
    return StaffUser(
      id: json['id'].toString(),
      name: json['name']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      role: StaffRoles.normalize(json['role']?.toString() ?? 'Kasir'),
      floorAssignment: json['floor_assignment']?.toString() ?? 'Lantai 1',
      password: rawPass.isNotEmpty
          ? rawPass
          : (rawPin.isNotEmpty ? rawPin : 'lyco1234'),
      pinCode: rawPin.isNotEmpty ? rawPin : '1234',
      phone: json['phone']?.toString() ?? '',
      isActive: (json['is_active'] is bool)
          ? (json['is_active'] as bool)
          : ((json['is_active'] as num?)?.toInt() ?? 1) == 1,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'username': username,
        'role': normalizedRole,
        'floor_assignment': floorAssignment,
        'password': password,
        'pin_code': pinCode,
        'phone': phone,
        'is_active': isActive,
        'created_at': createdAt.toUtc().toIso8601String(),
      };
}

/// Statistik kapasitas per tabel database
class TableStorageMetric {
  final String tableName;
  final String label;
  final int rowCount;
  final int bytes;

  const TableStorageMetric({
    required this.tableName,
    required this.label,
    required this.rowCount,
    required this.bytes,
  });

  double get sizeKB => bytes / 1024;
  double get sizeMB => bytes / (1024 * 1024);
}

/// Statistik Monitoring Kapasitas Database Supabase & Lokal
class DatabaseUsageStats {
  final int totalBytes;
  final int limitBytes; // Default Supabase Free Tier = 500 MB
  final int localSqliteBytes;
  final bool isLiveRemoteRpc;
  final List<TableStorageMetric> tables;
  final DateTime measuredAt;

  DatabaseUsageStats({
    required this.totalBytes,
    this.limitBytes = 500 * 1024 * 1024,
    this.localSqliteBytes = 0,
    this.isLiveRemoteRpc = false,
    required this.tables,
    DateTime? measuredAt,
  }) : measuredAt = measuredAt ?? DateTime.now();

  double get totalMB => totalBytes / (1024 * 1024);
  double get limitMB => limitBytes / (1024 * 1024);
  double get localMB => localSqliteBytes / (1024 * 1024);
  double get usageRatio =>
      limitBytes > 0 ? (totalBytes / limitBytes).clamp(0.0, 1.0) : 0.0;
  double get usagePercent => usageRatio * 100;
  int get totalRows => tables.fold(0, (s, t) => s + t.rowCount);
}

/// Catatan Penerimaan / Restock Barang dari Supplier (Tanggal, Supplier, No. Resi)
class RestockReceipt {
  final String id;
  final DateTime receiptDate;
  final String supplierName;
  final String trackingNo; // No. Resi / Bukti Surat Pengiriman
  final String productId;
  final String productName;
  final String floor;
  final int totalQty;
  final String note;
  final String actorName;
  final DateTime createdAt;

  RestockReceipt({
    required this.id,
    required this.receiptDate,
    required this.supplierName,
    required this.trackingNo,
    required this.productId,
    required this.productName,
    required this.floor,
    required this.totalQty,
    this.note = '',
    required this.actorName,
    required this.createdAt,
  });

  factory RestockReceipt.fromJson(Map<String, dynamic> json) => RestockReceipt(
        id: json['id'].toString(),
        receiptDate:
            DateTime.tryParse(json['receipt_date']?.toString() ?? '') ??
                DateTime.now(),
        supplierName: json['supplier_name']?.toString() ?? '',
        trackingNo: json['tracking_no']?.toString() ?? '',
        productId: json['product_id']?.toString() ?? '',
        productName: json['product_name']?.toString() ?? '',
        floor: json['floor']?.toString() ?? 'Lantai 1',
        totalQty: (json['total_qty'] as num?)?.toInt() ?? 0,
        note: json['note']?.toString() ?? '',
        actorName: json['actor_name']?.toString() ?? 'Alya Putri',
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'receipt_date': receiptDate.toIso8601String().split('T').first,
        'supplier_name': supplierName,
        'tracking_no': trackingNo,
        'product_id': productId,
        'product_name': productName,
        'floor': floor,
        'total_qty': totalQty,
        'note': note,
        'actor_name': actorName,
        'created_at': createdAt.toUtc().toIso8601String(),
      };
}

/// Retur & Pengawasan Produk Cacat ke Supplier sampai Pengganti Diterima Kembali
class DefectReturnRecord {
  final String id;
  final String returnNo; // e.g. RTR-CCT-261210-01
  final String productId;
  final String productName;
  final String variantId;
  final String variantLabel;
  final String floor;
  final int qty;
  final String supplierName;
  String trackingNoOut; // No. Resi kirim ke supplier
  String trackingNoIn; // No. Resi pengiriman pengganti dari supplier
  final String defectReason;
  String status; // Dilaporkan, Dikirim ke Supplier, Pengganti Dikirim, Diterima Kembali
  final String reportedBy;
  final DateTime reportedAt;
  DateTime? shippedAt;
  DateTime? receivedAt;
  String resolutionNote;

  static const List<String> statusFlow = [
    'Dilaporkan',
    'Dikirim ke Supplier',
    'Pengganti Dikirim',
    'Diterima Kembali',
  ];

  DefectReturnRecord({
    required this.id,
    required this.returnNo,
    required this.productId,
    required this.productName,
    required this.variantId,
    required this.variantLabel,
    required this.floor,
    required this.qty,
    required this.supplierName,
    this.trackingNoOut = '',
    this.trackingNoIn = '',
    required this.defectReason,
    this.status = 'Dilaporkan',
    required this.reportedBy,
    required this.reportedAt,
    this.shippedAt,
    this.receivedAt,
    this.resolutionNote = '',
  });

  int get statusStepIndex {
    final idx = statusFlow.indexOf(status);
    return idx < 0 ? 0 : idx;
  }

  bool get isCompleted => status == 'Diterima Kembali';

  factory DefectReturnRecord.fromJson(Map<String, dynamic> json) =>
      DefectReturnRecord(
        id: json['id'].toString(),
        returnNo: json['return_no']?.toString() ?? '',
        productId: json['product_id']?.toString() ?? '',
        productName: json['product_name']?.toString() ?? '',
        variantId: json['variant_id']?.toString() ?? '',
        variantLabel: json['variant_label']?.toString() ?? '',
        floor: json['floor']?.toString() ?? 'Lantai 1',
        qty: (json['qty'] as num?)?.toInt() ?? 1,
        supplierName: json['supplier_name']?.toString() ?? '',
        trackingNoOut: json['tracking_no_out']?.toString() ?? '',
        trackingNoIn: json['tracking_no_in']?.toString() ?? '',
        defectReason: json['defect_reason']?.toString() ?? '',
        status: json['status']?.toString() ?? 'Dilaporkan',
        reportedBy: json['reported_by']?.toString() ?? 'Alya Putri',
        reportedAt:
            DateTime.tryParse(json['reported_at']?.toString() ?? '') ??
                DateTime.now(),
        shippedAt: DateTime.tryParse(json['shipped_at']?.toString() ?? ''),
        receivedAt: DateTime.tryParse(json['received_at']?.toString() ?? ''),
        resolutionNote: json['resolution_note']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'return_no': returnNo,
        'product_id': productId,
        'product_name': productName,
        'variant_id': variantId,
        'variant_label': variantLabel,
        'floor': floor,
        'qty': qty,
        'supplier_name': supplierName,
        'tracking_no_out': trackingNoOut,
        'tracking_no_in': trackingNoIn,
        'defect_reason': defectReason,
        'status': status,
        'reported_by': reportedBy,
        'reported_at': reportedAt.toUtc().toIso8601String(),
        'shipped_at': shippedAt?.toUtc().toIso8601String(),
        'received_at': receivedAt?.toUtc().toIso8601String(),
        'resolution_note': resolutionNote,
      };
}

/// Rincian varian dalam 1 sesi Audit Stock Opname
class StockOpnameItemDetail {
  final String productId;
  final String productName;
  final String variantId;
  final String variantLabel;
  final int systemQty;
  final int actualQty;

  const StockOpnameItemDetail({
    required this.productId,
    required this.productName,
    required this.variantId,
    required this.variantLabel,
    required this.systemQty,
    required this.actualQty,
  });

  int get variance => actualQty - systemQty;

  factory StockOpnameItemDetail.fromJson(Map<String, dynamic> json) =>
      StockOpnameItemDetail(
        productId: json['product_id']?.toString() ?? '',
        productName: json['product_name']?.toString() ?? '',
        variantId: json['variant_id']?.toString() ?? '',
        variantLabel: json['variant_label']?.toString() ?? '',
        systemQty: (json['system_qty'] as num?)?.toInt() ?? 0,
        actualQty: (json['actual_qty'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'product_id': productId,
        'product_name': productName,
        'variant_id': variantId,
        'variant_label': variantLabel,
        'system_qty': systemQty,
        'actual_qty': actualQty,
      };
}

/// Historical Audit Stock Opname untuk verifikasi oleh Owner / Supervisor / Manager
class StockOpnameAuditRecord {
  final String id;
  final String auditNo; // e.g. OPN-LYCO-261210-01
  final String floor;
  final String categoryFilter;
  final String conductedBy;
  final String conductedRole;
  final DateTime conductedAt;
  final int totalVariantsChecked;
  final int discrepancyCount;
  final int totalQtyVariance;
  final String note;
  final List<StockOpnameItemDetail> items;
  String auditStatus; // Menunggu Audit, Disetujui
  String? auditedBy;
  DateTime? auditedAt;
  String? auditNote;

  StockOpnameAuditRecord({
    required this.id,
    required this.auditNo,
    required this.floor,
    this.categoryFilter = 'Semua',
    required this.conductedBy,
    required this.conductedRole,
    required this.conductedAt,
    required this.totalVariantsChecked,
    required this.discrepancyCount,
    required this.totalQtyVariance,
    this.note = '',
    this.items = const [],
    this.auditStatus = 'Menunggu Audit',
    this.auditedBy,
    this.auditedAt,
    this.auditNote,
  });

  bool get isApproved => auditStatus == 'Disetujui';

  factory StockOpnameAuditRecord.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List?) ?? [];
    return StockOpnameAuditRecord(
      id: json['id'].toString(),
      auditNo: json['audit_no']?.toString() ?? '',
      floor: json['floor']?.toString() ?? 'Lantai 1',
      categoryFilter: json['category_filter']?.toString() ?? 'Semua',
      conductedBy: json['conducted_by']?.toString() ?? 'Alya Putri',
      conductedRole: json['conducted_role']?.toString() ?? 'Kasir',
      conductedAt:
          DateTime.tryParse(json['conducted_at']?.toString() ?? '') ??
              DateTime.now(),
      totalVariantsChecked:
          (json['total_variants_checked'] as num?)?.toInt() ?? 0,
      discrepancyCount: (json['discrepancy_count'] as num?)?.toInt() ?? 0,
      totalQtyVariance: (json['total_qty_variance'] as num?)?.toInt() ?? 0,
      note: json['note']?.toString() ?? '',
      items: rawItems
          .map((e) =>
              StockOpnameItemDetail.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      auditStatus: json['audit_status']?.toString() ?? 'Menunggu Audit',
      auditedBy: json['audited_by']?.toString(),
      auditedAt: DateTime.tryParse(json['audited_at']?.toString() ?? ''),
      auditNote: json['audit_note']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'audit_no': auditNo,
        'floor': floor,
        'category_filter': categoryFilter,
        'conducted_by': conductedBy,
        'conducted_role': conductedRole,
        'conducted_at': conductedAt.toUtc().toIso8601String(),
        'total_variants_checked': totalVariantsChecked,
        'discrepancy_count': discrepancyCount,
        'total_qty_variance': totalQtyVariance,
        'note': note,
        'items': items.map((i) => i.toJson()).toList(),
        'audit_status': auditStatus,
        'audited_by': auditedBy,
        'audited_at': auditedAt?.toUtc().toIso8601String(),
        'audit_note': auditNote,
      };
}

/// Konfigurasi Printer Thermal / Label (Bluetooth, Wi-Fi TCP 9100, atau System Print)
class PrinterConfig {
  String connectionType; // 'wifi', 'bluetooth', 'system'
  String wifiIp;
  int wifiPort;
  String bluetoothName;
  String bluetoothAddress;
  int paperWidthMm; // 58 atau 80

  PrinterConfig({
    this.connectionType = 'wifi',
    this.wifiIp = '192.168.1.100',
    this.wifiPort = 9100,
    this.bluetoothName = 'Thermal BT Printer',
    this.bluetoothAddress = '00:11:22:33:44:55',
    this.paperWidthMm = 58,
  });

  factory PrinterConfig.fromJson(Map<String, dynamic> json) => PrinterConfig(
        connectionType: json['connection_type']?.toString() ?? 'wifi',
        wifiIp: json['wifi_ip']?.toString() ?? '192.168.1.100',
        wifiPort: (json['wifi_port'] as num?)?.toInt() ?? 9100,
        bluetoothName:
            json['bluetooth_name']?.toString() ?? 'Thermal BT Printer',
        bluetoothAddress:
            json['bluetooth_address']?.toString() ?? '00:11:22:33:44:55',
        paperWidthMm: (json['paper_width_mm'] as num?)?.toInt() ?? 58,
      );

  Map<String, dynamic> toJson() => {
        'connection_type': connectionType,
        'wifi_ip': wifiIp,
        'wifi_port': wifiPort,
        'bluetooth_name': bluetoothName,
        'bluetooth_address': bluetoothAddress,
        'paper_width_mm': paperWidthMm,
      };
}

/// Mode pencarian Katalog (Sesi 2 Item 4):
/// Nama (Semua / Depan / Tengah / Akhir) dan Kode SKU / Stock Code
enum CatalogSearchMode {
  all, // Cocok di mana saja pada nama atau SKU
  prefix, // Nama diawali kata kunci (Depan)
  middle, // Nama mengandung kata kunci di bagian tengah
  suffix, // Nama diakhiri kata kunci (Akhir)
  sku, // Kode SKU produk atau SKU varian (Stock Code)
}

extension CatalogSearchModeX on CatalogSearchMode {
  String get label => switch (this) {
        CatalogSearchMode.all => 'Semua',
        CatalogSearchMode.prefix => 'Nama (Depan)',
        CatalogSearchMode.middle => 'Nama (Tengah)',
        CatalogSearchMode.suffix => 'Nama (Akhir)',
        CatalogSearchMode.sku => 'Kode SKU / Stock',
      };

  bool matches(Product product, String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    final name = product.name.trim().toLowerCase();
    final sku = product.sku.trim().toLowerCase();
    final variantSkus = product.variants
        .map((v) => (v.skuVariant ?? '').trim().toLowerCase())
        .where((s) => s.isNotEmpty);

    switch (this) {
      case CatalogSearchMode.all:
        return name.contains(q) ||
            sku.contains(q) ||
            variantSkus.any((vs) => vs.contains(q));
      case CatalogSearchMode.prefix:
        return name.startsWith(q);
      case CatalogSearchMode.middle:
        if (!name.contains(q)) return false;
        // Cocok di bagian tengah (bukan semata awalan & bukan semata akhiran jika panjang memungkinkan)
        final idx = name.indexOf(q);
        if (name.length > q.length) {
          final insideMiddle = idx > 0 && (idx + q.length) < name.length;
          if (insideMiddle) return true;
          // Cek kemunculan berikutnya di tengah jika juga muncul di awal
          final nextIdx = name.indexOf(q, 1);
          if (nextIdx > 0 && (nextIdx + q.length) < name.length) return true;
          // Jika kata kunci berupa kata tengah (dipisahkan spasi)
          final words = name.split(RegExp(r'\s+'));
          if (words.length >= 3) {
            for (int i = 1; i < words.length - 1; i++) {
              if (words[i].contains(q)) return true;
            }
          }
          return false;
        }
        return true;
      case CatalogSearchMode.suffix:
        return name.endsWith(q);
      case CatalogSearchMode.sku:
        return sku.contains(q) || variantSkus.any((vs) => vs.contains(q));
    }
  }
}

/// Riwayat Historical Transfer Lantai (Sesi 2 Item 1):
/// Nama Pengguna, Item, Qty, Arah Lantai, & Reason / Alasan Transfer
class FloorTransferRecord {
  final String id;
  final String transferNo; // e.g. TRF-LYCO-261211-01
  final String productId;
  final String productSku;
  final String productName;
  final String variantId;
  final String variantLabel;
  final String fromFloor;
  final String toFloor;
  final int qty;
  final String reason;
  final String userName;
  final String userRole;
  final DateTime createdAt;

  const FloorTransferRecord({
    required this.id,
    required this.transferNo,
    required this.productId,
    required this.productSku,
    required this.productName,
    required this.variantId,
    required this.variantLabel,
    required this.fromFloor,
    required this.toFloor,
    required this.qty,
    required this.reason,
    required this.userName,
    required this.userRole,
    required this.createdAt,
  });

  factory FloorTransferRecord.fromJson(Map<String, dynamic> json) =>
      FloorTransferRecord(
        id: json['id'].toString(),
        transferNo: json['transfer_no']?.toString() ?? '',
        productId: json['product_id']?.toString() ?? '',
        productSku: json['product_sku']?.toString() ?? '',
        productName: json['product_name']?.toString() ?? '',
        variantId: json['variant_id']?.toString() ?? '',
        variantLabel: json['variant_label']?.toString() ?? '',
        fromFloor: json['from_floor']?.toString() ?? 'Lantai 1',
        toFloor: json['to_floor']?.toString() ?? 'Lantai 2',
        qty: (json['qty'] as num?)?.toInt() ?? 0,
        reason: json['reason']?.toString() ?? '',
        userName: json['user_name']?.toString() ?? 'Staff',
        userRole: json['user_role']?.toString() ?? 'Kasir',
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'transfer_no': transferNo,
        'product_id': productId,
        'product_sku': productSku,
        'product_name': productName,
        'variant_id': variantId,
        'variant_label': variantLabel,
        'from_floor': fromFloor,
        'to_floor': toFloor,
        'qty': qty,
        'reason': reason,
        'user_name': userName,
        'user_role': userRole,
        'created_at': createdAt.toUtc().toIso8601String(),
      };
}

/// Monitoring Pemesanan / Restock PO Khusus Supervisor (Manager) & Owner (Admin)
/// Relasional langsung terhadap products & product_variants (Sesi 2 Item 2)
class RestockOrderRecord {
  static const List<String> statusFlow = [
    'Dipesan',
    'Diproses Supplier',
    'Dikirim',
    'Diterima',
    'Dibatalkan',
  ];

  final String id;
  final String poNumber; // e.g. PO-LYCO-261211-01
  final String productId;
  final String productSku;
  final String productName;
  final String variantId;
  final String variantLabel;
  final String targetFloor;
  final String supplierName;
  final int orderedQty;
  int receivedQty;
  final double unitCost;
  String status;
  String trackingNo;
  String note;
  final String orderedBy;
  final DateTime orderedAt;
  final DateTime? expectedDate;
  DateTime? receivedAt;

  RestockOrderRecord({
    required this.id,
    required this.poNumber,
    required this.productId,
    required this.productSku,
    required this.productName,
    required this.variantId,
    required this.variantLabel,
    required this.targetFloor,
    required this.supplierName,
    required this.orderedQty,
    this.receivedQty = 0,
    this.unitCost = 0,
    this.status = 'Dipesan',
    this.trackingNo = '',
    this.note = '',
    required this.orderedBy,
    required this.orderedAt,
    this.expectedDate,
    this.receivedAt,
  });

  double get estimatedTotalCost => orderedQty * unitCost;
  bool get isCompleted => status == 'Diterima';
  bool get isCancelled => status == 'Dibatalkan';
  bool get isOpen => !isCompleted && !isCancelled;

  int get stageIndex {
    final i = statusFlow.indexOf(status);
    return i < 0 ? 0 : i;
  }

  factory RestockOrderRecord.fromJson(Map<String, dynamic> json) =>
      RestockOrderRecord(
        id: json['id'].toString(),
        poNumber: json['po_number']?.toString() ?? '',
        productId: json['product_id']?.toString() ?? '',
        productSku: json['product_sku']?.toString() ?? '',
        productName: json['product_name']?.toString() ?? '',
        variantId: json['variant_id']?.toString() ?? '',
        variantLabel: json['variant_label']?.toString() ?? '',
        targetFloor: json['target_floor']?.toString() ?? 'Lantai 1',
        supplierName: json['supplier_name']?.toString() ?? '',
        orderedQty: (json['ordered_qty'] as num?)?.toInt() ?? 0,
        receivedQty: (json['received_qty'] as num?)?.toInt() ?? 0,
        unitCost: (json['unit_cost'] as num?)?.toDouble() ?? 0,
        status: json['status']?.toString() ?? 'Dipesan',
        trackingNo: json['tracking_no']?.toString() ?? '',
        note: json['note']?.toString() ?? '',
        orderedBy: json['ordered_by']?.toString() ?? 'Admin',
        orderedAt: DateTime.tryParse(json['ordered_at']?.toString() ?? '') ??
            DateTime.now(),
        expectedDate: json['expected_date'] != null
            ? DateTime.tryParse(json['expected_date'].toString())
            : null,
        receivedAt: json['received_at'] != null
            ? DateTime.tryParse(json['received_at'].toString())
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'po_number': poNumber,
        'product_id': productId,
        'product_sku': productSku,
        'product_name': productName,
        'variant_id': variantId,
        'variant_label': variantLabel,
        'target_floor': targetFloor,
        'supplier_name': supplierName,
        'ordered_qty': orderedQty,
        'received_qty': receivedQty,
        'unit_cost': unitCost,
        'status': status,
        'tracking_no': trackingNo,
        'note': note,
        'ordered_by': orderedBy,
        'ordered_at': orderedAt.toUtc().toIso8601String(),
        'expected_date': expectedDate?.toUtc().toIso8601String(),
        'received_at': receivedAt?.toUtc().toIso8601String(),
      };
}
