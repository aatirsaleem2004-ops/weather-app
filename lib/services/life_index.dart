// Life Index — derived locally from the weather values, because
// WeatherAPI.com does not provide a "Life Index" field. Pure function,
// unit-tested. Wording follows the reference screenshots where applicable.

class LifeIndexItem {
  /// Icon key mapped to an IconData by the UI (keeps this file UI-free).
  final String iconKey;
  final String text;
  const LifeIndexItem({required this.iconKey, required this.text});
}

List<LifeIndexItem> buildLifeIndex({
  required double tempC,
  required double uv,
  required int humidity,
  required double windKph,
  required double precipMm,
  required String conditionText,
}) {
  final items = <LifeIndexItem>[];

  // 1 — UV / sun protection.
  if (uv <= 2) {
    items.add(
      const LifeIndexItem(
        iconKey: 'sunscreen',
        text: 'Low UV, no protection needed',
      ),
    );
  } else if (uv <= 5) {
    items.add(
      const LifeIndexItem(
        iconKey: 'sunscreen',
        text: 'Moderate UV, use sunscreen outdoors',
      ),
    );
  } else {
    items.add(
      const LifeIndexItem(
        iconKey: 'sunscreen',
        text: 'High UV, wear sunscreen and a hat',
      ),
    );
  }

  // 2 — Exercise.
  if (precipMm > 0) {
    items.add(
      const LifeIndexItem(
        iconKey: 'exercise',
        text: 'Rain expected, better to exercise indoors',
      ),
    );
  } else if (tempC >= 10 && tempC <= 28) {
    items.add(
      const LifeIndexItem(
        iconKey: 'exercise',
        text: 'Cool weather, great for exercise',
      ),
    );
  } else if (tempC > 28) {
    items.add(
      const LifeIndexItem(
        iconKey: 'exercise',
        text: 'Hot weather, exercise early or late',
      ),
    );
  } else {
    items.add(
      const LifeIndexItem(
        iconKey: 'exercise',
        text: 'Cold weather, warm up well before exercise',
      ),
    );
  }

  // 3 — Clothing.
  if (tempC >= 25) {
    items.add(
      const LifeIndexItem(
        iconKey: 'clothing',
        text: 'Wear light, breathable clothing, strict sun protection',
      ),
    );
  } else if (tempC >= 15) {
    items.add(
      const LifeIndexItem(
        iconKey: 'clothing',
        text: 'Wear light, breathable clothing, strict sun protection',
      ),
    );
  } else if (tempC >= 5) {
    items.add(
      const LifeIndexItem(
        iconKey: 'clothing',
        text: 'Wear a light jacket, it feels cool outside',
      ),
    );
  } else {
    items.add(
      const LifeIndexItem(
        iconKey: 'clothing',
        text: 'Wear warm layers, it is very cold outside',
      ),
    );
  }

  // 4 — Cold / health risk.
  if (tempC < 20) {
    items.add(
      const LifeIndexItem(
        iconKey: 'health',
        text: 'Cooling weather, higher risk of catching a cold',
      ),
    );
  } else if (tempC > 32) {
    items.add(
      const LifeIndexItem(
        iconKey: 'health',
        text: 'Hot weather, stay hydrated and avoid the midday sun',
      ),
    );
  } else {
    items.add(
      const LifeIndexItem(
        iconKey: 'health',
        text: 'Comfortable weather, low risk of catching a cold',
      ),
    );
  }

  // 5 — Sightseeing / outdoors.
  if (precipMm > 0) {
    items.add(
      const LifeIndexItem(
        iconKey: 'sightseeing',
        text: 'Wet weather, carry an umbrella for sightseeing',
      ),
    );
  } else {
    items.add(
      const LifeIndexItem(
        iconKey: 'sightseeing',
        text: 'Nice weather, good for outdoor sightseeing',
      ),
    );
  }

  // 6 — Mosquitoes.
  if (humidity < 40 && tempC > 15) {
    items.add(
      const LifeIndexItem(
        iconKey: 'mosquito',
        text: 'Many mosquitoes, use repellent and clear stagnant water',
      ),
    );
  } else if (humidity >= 60) {
    items.add(
      const LifeIndexItem(
        iconKey: 'mosquito',
        text: 'Humid weather, mosquitoes are active, use repellent',
      ),
    );
  } else {
    items.add(
      const LifeIndexItem(
        iconKey: 'mosquito',
        text: 'Few mosquitoes expected today',
      ),
    );
  }

  return items;
}

/// Humidity comfort label + advice, as on the reference home card.
({String title, String text}) humidityAdvice(int humidity) {
  if (humidity < 30) {
    return (
      title: 'Slightly Dry',
      text:
          'The humidity is $humidity%. The climate is mild and slightly dry, perfect for ventilating and staying fresh.',
    );
  }
  if (humidity < 50) {
    return (
      title: 'Comfortable',
      text:
          'The humidity is $humidity%. The air feels comfortable, good for outdoor activities.',
    );
  }
  if (humidity < 70) {
    return (
      title: 'Slightly Humid',
      text:
          'The humidity is $humidity%. The air feels a little humid, stay hydrated and ventilate rooms.',
    );
  }
  return (
    title: 'Very Humid',
    text:
        'The humidity is $humidity%. The air is very humid, drink plenty of water and avoid heavy activity.',
  );
}

String windAdvice(double windKph) {
  if (windKph < 5) {
    return 'Gentle breeze, slightly eases the heat';
  }
  if (windKph < 20) return 'Light wind, pleasant for outdoor activities';
  if (windKph < 40) return 'Moderate wind, hold on to loose items';
  return 'Strong wind, be careful outdoors';
}

String aqiLabel(int? usEpaIndex) {
  switch (usEpaIndex) {
    case 1:
      return 'Good';
    case 2:
      return 'Moderate';
    case 3:
      return 'Unhealthy for sensitive groups';
    case 4:
      return 'Unhealthy';
    case 5:
      return 'Very Unhealthy';
    case 6:
      return 'Hazardous';
    default:
      return 'Heavy pollution';
  }
}

String uvLabel(double uv) {
  if (uv <= 2) return 'Weakest';
  if (uv <= 5) return 'Moderate';
  if (uv <= 7) return 'High';
  if (uv <= 10) return 'Very High';
  return 'Extreme';
}
