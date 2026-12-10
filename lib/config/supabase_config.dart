class SupabaseConfig {
  /// Project URL dari Supabase Dashboard -> Settings -> API
  /// (Harus base URL proyek, TANPA akhiran /rest/v1/)
  static const String supabaseUrl = 'https://ggcgxickjklrjlizwrji.supabase.co';

  /// Publishable / Anon Key dari Supabase Dashboard -> Settings -> API
  static const String supabaseAnonKey =
      'sb_publishable_SjqxmLXD0_KSOpBuKigZkQ_0yeashUS';

  /// Nama bucket di Supabase Storage untuk menyimpan foto katalog produk
  static const String productImagesBucket = 'product-images';

  /// Base URL yang sudah dinormalisasi agar bebas dari path /rest/v1/ atau slash ganda
  static String get normalizedUrl {
    var u = supabaseUrl.trim();
    if (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    const restSuffix = '/rest/v1';
    if (u.endsWith(restSuffix)) {
      u = u.substring(0, u.length - restSuffix.length);
    }
    return u;
  }

  /// Mengecek apakah kredensial Supabase sudah diisi.
  /// Jika false, aplikasi otomatis berjalan dalam Mode Demo Lokal
  /// agar tampilan & fitur bisa langsung diuji tanpa error.
  static bool get isConfigured =>
      normalizedUrl.startsWith('https://') &&
      !normalizedUrl.contains('YOUR_SUPABASE_URL') &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseAnonKey.contains('YOUR_SUPABASE_ANON_KEY');
}
