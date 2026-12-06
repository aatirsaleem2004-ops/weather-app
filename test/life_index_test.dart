import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/services/life_index.dart';

void main() {
  test('sample Vehari weather gives the 6 reference Life Index items', () {
    final items = buildLifeIndex(
      tempC: 18,
      uv: 1,
      humidity: 27,
      windKph: 2.8,
      precipMm: 0,
      conditionText: 'Overcast',
    );
    expect(items.length, 6);
    final texts = items.map((i) => i.text).join(' | ');
    expect(texts, contains('Low UV, no protection needed'));
    expect(texts, contains('Cool weather, great for exercise'));
    expect(texts, contains('Wear light, breathable clothing'));
    expect(texts, contains('higher risk of catching a cold'));
    expect(texts, contains('good for outdoor sightseeing'));
    expect(texts, contains('Many mosquitoes'));
  });

  test('hot, rainy weather changes the advice', () {
    final items = buildLifeIndex(
      tempC: 35,
      uv: 9,
      humidity: 70,
      windKph: 12,
      precipMm: 2.5,
      conditionText: 'Rain',
    );
    expect(items.length, 6);
    final texts = items.map((i) => i.text).join(' | ');
    expect(texts, contains('High UV'));
    expect(texts, contains('indoors'));
    expect(texts, contains('umbrella'));
  });

  test('humidity advice matches the reference card', () {
    final dry = humidityAdvice(27);
    expect(dry.title, 'Slightly Dry');
    expect(dry.text, contains('27%'));
    expect(humidityAdvice(45).title, 'Comfortable');
    expect(humidityAdvice(80).title, 'Very Humid');
  });

  test('UV / AQI / wind labels', () {
    expect(uvLabel(1), 'Weakest');
    expect(uvLabel(9), 'Very High');
    expect(aqiLabel(1), 'Good');
    expect(aqiLabel(5), 'Very Unhealthy');
    expect(aqiLabel(null), 'Heavy pollution');
    expect(windAdvice(2.8), contains('Gentle breeze'));
  });
}
