import 'package:flutter_test/flutter_test.dart';
import 'package:pouapp/features/workspace/data/freight_street_map.dart';
import 'package:pouapp/features/workspace/domain/freight_route.dart';

void main() {
  test('parses real street and railway geometry from OpenStreetMap', () {
    final ways = parseFreightStreetWays({
      'elements': [
        {
          'tags': {'highway': 'residential', 'name': 'Rua do Orfanato'},
          'geometry': [
            {'lat': -24.5135, 'lon': -48.8536},
            {'lat': -24.5130, 'lon': -48.8539},
          ],
        },
        {
          'tags': {'railway': 'rail', 'name': 'Ramal de Apiaí'},
          'geometry': [
            {'lat': -24.5120, 'lon': -48.8520},
            {'lat': -24.5110, 'lon': -48.8515},
          ],
        },
      ],
    });

    expect(ways, hasLength(2));
    expect(ways.first.name, 'Rua do Orfanato');
    expect(ways.last.railway, isTrue);
    expect(
      freightStreetLabels(
        ways,
        const FreightLatLng(-24.5130, -48.8539),
      ).single.name,
      'Rua do Orfanato',
    );
    expect(
      freightStreetLabels(
        ways,
        const FreightLatLng(-24.5130, -48.8539),
        hideNames: const {'Rua do Orfanato'},
      ),
      isEmpty,
    );
    expect(
      freightStreetLabelAngle(streetBearing: 90, mapRotation: 0),
      closeTo(0, 0.001),
    );
    expect(
      freightStreetLabelAngle(streetBearing: 0, mapRotation: 0).abs(),
      closeTo(1.5708, 0.001),
    );
  });

  test(
    'parses gray streets and the railway from an OpenStreetMap map download',
    () {
      const xml = '''
<osm>
  <node id="1" lat="-24.5146" lon="-48.8545"/>
  <node id="2" lat="-24.5149" lon="-48.8544"/>
  <node id="3" lat="-24.5138" lon="-48.8520"/>
  <node id="4" lat="-24.5130" lon="-48.8515"/>
  <way id="10">
    <nd ref="1"/>
    <nd ref="2"/>
    <tag k="highway" v="residential"/>
    <tag k="name" v="Rua Manoel Pacheco de Carvalho"/>
  </way>
  <way id="11">
    <nd ref="3"/>
    <nd ref="4"/>
    <tag k="railway" v="rail"/>
    <tag k="name" v="Ramal de Apiaí"/>
  </way>
</osm>
''';
      final ways = parseFreightOsmMapXml(xml);

      expect(ways, hasLength(2));
      expect(ways.first.name, 'Rua Ernesto dos Santos Lisboa');
      expect(ways.first.kind, 'residential');
      expect(ways.last.railway, isTrue);
    },
  );
}
