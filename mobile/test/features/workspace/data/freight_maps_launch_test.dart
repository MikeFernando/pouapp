import 'package:flutter_test/flutter_test.dart';
import 'package:pouapp/features/workspace/data/freight_maps_launch.dart';
import 'package:pouapp/features/workspace/data/freight_route_service.dart';
import 'package:pouapp/features/workspace/domain/freight_route.dart';

void main() {
  test('saved places become searchable destinations', () {
    expect(
      freightSearchQuery('Casa'),
      'Rua Ernesto dos Santos Lisboa, 45, Alto da Tenda, Apiaí, SP, 18321-188',
    );
    expect(
      freightSearchQuery('João Cândido Oliveira, 10, Pinheiros, Apiaí, São Paulo'),
      'Rua João Cândido de Oliveira, 10, Apiaí, SP',
    );
    expect(freightSearchQuery('Ceasa'), 'Ceasa Curitiba, PR');
    expect(freightSearchQuery('970 Rua José'), 'Rua José, 970, Apiaí, SP');
    expect(freightSearchQuery('Tunas do Paraná, PR'), 'Tunas do Paraná, PR');
    expect(isFreightHomeAddress('Casa'), isTrue);
    expect(
      freightLocalStreetName(
        'Rua Manoel Pacheco de Carvalho',
        freightHomePoint,
      ),
      'Rua Ernesto dos Santos Lisboa',
    );
  });

  test('directions try Waze first, then Google Maps from the current point', () {
    final uris = freightDirectionUris(
      destination: 'Ceasa Curitiba, PR',
      origin: const FreightGeoPoint(-24.5094, -48.8426),
    );

    expect(uris, hasLength(3));
    expect(uris[0].scheme, 'waze');
    expect(uris[0].queryParameters['q'], 'Ceasa Curitiba, PR');
    expect(uris[0].queryParameters['navigate'], 'yes');

    expect(uris[1].host, 'www.google.com');
    expect(uris[1].path, '/maps/dir/');
    expect(uris[1].queryParameters['origin'], '-24.5094,-48.8426');
    expect(uris[1].queryParameters['destination'], 'Ceasa Curitiba, PR');
    expect(uris[1].queryParameters['travelmode'], 'driving');
    expect(uris[1].queryParameters['dir_action'], 'navigate');

    expect(uris[2].scheme, 'google.navigation');
    expect(uris[2].toString(), contains('Ceasa'));
  });
}
