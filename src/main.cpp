#include <Arduino.h>
#include <Preferences.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLE2902.h>
#include "HX711.h"

// --- Laitteisto (FireBeetle 2 ESP32-E) ---
// HX711: DOUT -> D3 (GPIO26), SCK -> D2 (GPIO25). HX711 VCC 3.3 V:een!
#define HX711_DOUT D3
#define HX711_CLK  D2

// --- BLE-protokolla (sama sovelluksessa: ios/SuksiVaaka/BLEProtocol.swift) ---
#define DEVICE_NAME      "SuksiVaaka"
#define SERVICE_UUID     "7d0e1000-5a1b-4c8e-9f3a-2b6d8c4e1a00"
// Mittaus (read/notify), 12 tavua little-endian:
//   int32 raw (taara vähennetty), float32 kg, float32 kerroin (0 = ei kalibroitu)
#define MEASUREMENT_UUID "7d0e1001-5a1b-4c8e-9f3a-2b6d8c4e1a00"
// Komento (write), UTF-8: "t" = taaraus, "c <kg>" = kalibrointi tunnetulla kuormalla
#define COMMAND_UUID     "7d0e1002-5a1b-4c8e-9f3a-2b6d8c4e1a00"
// Vastaus (read/notify), UTF-8: "OK ..." tai "VIRHE: ..."
#define RESPONSE_UUID    "7d0e1003-5a1b-4c8e-9f3a-2b6d8c4e1a00"

HX711 scale;
Preferences prefs;

// Kalibrointikerroin (raakalukemaa / kg), tallennetaan flashiin
float calibration_factor = 0.0f;  // 0 = ei kalibroitu

BLECharacteristic *measurementChar;
BLECharacteristic *responseChar;
volatile bool bleConnected = false;

// BLE-callbackit ajetaan eri taskissa: komento välitetään loop():lle
portMUX_TYPE cmdMux = portMUX_INITIALIZER_UNLOCKED;
char pendingCommand[32];
bool hasPendingCommand = false;

void queueCommand(const std::string &cmd) {
  portENTER_CRITICAL(&cmdMux);
  strncpy(pendingCommand, cmd.c_str(), sizeof(pendingCommand) - 1);
  pendingCommand[sizeof(pendingCommand) - 1] = '\0';
  hasPendingCommand = true;
  portEXIT_CRITICAL(&cmdMux);
}

class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer *) override { bleConnected = true; }
  void onDisconnect(BLEServer *server) override {
    bleConnected = false;
    server->getAdvertising()->start();  // salli uusi yhteys
  }
};

class CommandCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override { queueCommand(c->getValue()); }
};

void respond(const String &msg) {
  Serial.println(msg);
  responseChar->setValue(msg.c_str());
  if (bleConnected) responseChar->notify();
}

// Komennot (sarjaportti tai BLE):
//   t        = taaraus (nollaus)
//   c <kg>   = kalibrointi: kuormita tunnetulla voimalla ja anna se kiloina
void handleCommand(String line) {
  line.trim();
  if (line == "t") {
    if (!scale.wait_ready_timeout(1000)) {
      respond("VIRHE: HX711 ei vastaa");
      return;
    }
    scale.tare(20);
    respond("OK Taarattu");
  } else if (line.startsWith("c")) {
    line.replace(',', '.');
    float known = line.substring(1).toFloat();
    if (known <= 0) {
      respond("VIRHE: Anna kuorma kiloina, esim. c 5.0");
      return;
    }
    if (!scale.wait_ready_timeout(1000)) {
      respond("VIRHE: HX711 ei vastaa");
      return;
    }
    long raw = scale.get_value(20);
    float f = raw / known;
    if (fabsf(f) < 100.0f) {
      respond("VIRHE: Lukema liian pieni - onko kuorma kennolla?");
      return;
    }
    calibration_factor = f;
    prefs.putFloat("factor", calibration_factor);
    respond("OK Kalibroitu, kerroin = " + String(calibration_factor, 1));
  } else if (line.length() > 0) {
    respond("VIRHE: Tuntematon komento: " + line);
  }
}

void setupBLE() {
  BLEDevice::init(DEVICE_NAME);
  BLEServer *server = BLEDevice::createServer();
  server->setCallbacks(new ServerCallbacks());

  BLEService *service = server->createService(SERVICE_UUID);

  measurementChar = service->createCharacteristic(
      MEASUREMENT_UUID,
      BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);
  measurementChar->addDescriptor(new BLE2902());

  BLECharacteristic *commandChar = service->createCharacteristic(
      COMMAND_UUID,
      BLECharacteristic::PROPERTY_WRITE | BLECharacteristic::PROPERTY_WRITE_NR);
  commandChar->setCallbacks(new CommandCallbacks());

  responseChar = service->createCharacteristic(
      RESPONSE_UUID,
      BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);
  responseChar->addDescriptor(new BLE2902());
  responseChar->setValue("");

  service->start();

  BLEAdvertising *adv = BLEDevice::getAdvertising();
  adv->addServiceUUID(SERVICE_UUID);
  adv->setScanResponse(true);
  BLEDevice::startAdvertising();
}

void setup() {
  Serial.begin(115200);
  Serial.setTimeout(50);

  prefs.begin("suksivaaka", false);
  calibration_factor = prefs.getFloat("factor", 0.0f);

  scale.begin(HX711_DOUT, HX711_CLK);
  delay(1000);
  if (scale.wait_ready_timeout(2000)) {
    scale.tare(20);
  } else {
    Serial.println("VIRHE: HX711 ei vastaa");
  }

  setupBLE();
}

void loop() {
  if (Serial.available()) {
    handleCommand(Serial.readStringUntil('\n'));
  }

  char cmd[sizeof(pendingCommand)];
  bool haveCmd = false;
  portENTER_CRITICAL(&cmdMux);
  if (hasPendingCommand) {
    memcpy(cmd, pendingCommand, sizeof(cmd));
    hasPendingCommand = false;
    haveCmd = true;
  }
  portEXIT_CRITICAL(&cmdMux);
  if (haveCmd) handleCommand(String(cmd));

  if (!scale.wait_ready_timeout(1000)) {
    Serial.println("VIRHE: HX711 ei vastaa");
    return;
  }

  int32_t raw = scale.get_value(5);  // taara vähennetty, ~0,5 s (10 SPS)
  bool calibrated = calibration_factor != 0.0f;
  float kg = calibrated ? raw / calibration_factor : 0.0f;

  // BLE
  uint8_t payload[12];
  memcpy(payload, &raw, 4);
  memcpy(payload + 4, &kg, 4);
  memcpy(payload + 8, &calibration_factor, 4);
  measurementChar->setValue(payload, sizeof(payload));
  if (bleConnected) measurementChar->notify();

  // Sarjaportti
  Serial.print("Raw: ");
  Serial.print(raw);
  Serial.print(" | Paino: ");
  if (calibrated) {
    Serial.print(kg, 2);
    Serial.println(" kg");
  } else {
    Serial.println("(ei kalibroitu, aja: c <kg>)");
  }
}
