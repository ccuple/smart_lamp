import 'package:material_ui/material_ui.dart';

// Кольори інтерфейсу
const Color kBgDark = Color(0xFF121212);
const Color kCardDark = Color(0xFF1E1E1E);
const Color kAccentOrange = Color(0xFFFF9900);
const Color kAccentBlue = Color(0xFF146ED3);
const Color kDangerRed = Color(0xFFE53935);
const Color kTextGray = Color(0xFF888888);

// BLE UUID та параметри прив'язки
const String kLampDeviceNameFilter = "Smart_Lamp";
const int kStaticBlePin = 482915;
const String kBleBondChannel = "com.pysar.lampnight/ble_bond";

const String kBleServiceUuid = "4faac861-11a3-45d6-9667-307a79a81540";
const String kBleCharMainUuid = "6d6534e7-b157-4a41-83b0-5d03011a6b61";
const String kBleCharOtaUuid = "6d6534e7-b157-4a41-83b0-5d03011a6b62";

// Посилання для OTA-оновлень
const String kGithubBaseUrl =
    "https://github.com/ccuple/smart_lamp/releases/download/v";
