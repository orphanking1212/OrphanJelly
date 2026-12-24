import 'package:dio/dio.dart';
import '../kids.dart';
import 'device_identity.dart';
import 'jellyfin_api.dart';

String get _client => DeviceIdentity.authHeader;

class LibraryItem {
  final String id;
  final String name;
  final String type;
  final int? year;
  const LibraryItem({
    required this.id,
    required this.name,
    required this.type,
    this.year,
  });

  factory LibraryItem.fromJson(Map<String, dynamic> j) => LibraryItem(
        id: j['Id'] as String,
        name: (j['Name'] ?? 'Unknown') as String,
        type: (j['Type'] ?? '') as String,
        year: j['ProductionYear'] as int?,
      );
}

class ItemsPage {
  final List<LibraryItem> items;
  final int total;
  const ItemsPage({required this.items, required this.total});
}

String posterUrl(Session s, String itemId) =>
    '${s.baseUrl}/Items/$itemId/Images/Primary?maxHeight=400&api_key=${s.token}';

class ItemsApi {
  Future<ItemsPage> items(
    Session s,
    String parentId, {
    int startIndex = 0,
    int limit = 60,
    String search = '',
  }) async {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
    ))
      ..interceptors.add(KidsFilter(s));
    final r = await dio.get(
      '${s.baseUrl}/Items',
      queryParameters: {
        'parentId': parentId,
        'userId': s.userId,
        'sortBy': 'SortName',
        'sortOrder': 'Ascending',
        'startIndex': startIndex,
        'limit': limit,
        'fields': 'PrimaryImageAspectRatio',
        if (search.isNotEmpty) 'searchTerm': search,
      },
      options: Options(
        headers: {'Authorization': '$_client, Token="${s.token}"'},
      ),
    );
    final d = r.data as Map<String, dynamic>;
    final list = (d['Items'] as List)
        .map((e) => LibraryItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return ItemsPage(
        items: list, total: (d['TotalRecordCount'] ?? list.length) as int);
  }
}
