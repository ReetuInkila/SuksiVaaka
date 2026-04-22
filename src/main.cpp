#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include "HX711.h"

// OLED
#define SCREEN_WIDTH 128
#define SCREEN_HEIGHT 32
Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, -1);

// HX711 pinnit (ESP32)
#define DOUT  4
#define CLK   5

HX711 scale;

// Säädä tämä kalibroinnissa
float calibration_factor = -7050;

// I2C pinnit ESP32
#define SDA_PIN 21
#define SCL_PIN 22

void setup() {
Serial.begin(115200);

// I2C init
Wire.begin(SDA_PIN, SCL_PIN);

// OLED init
if (!display.begin(SSD1306_SWITCHCAPVCC, 0x3C)) {
while (true);
}

display.clearDisplay();
display.setTextColor(SSD1306_WHITE);
display.setTextSize(1);

// Taarataan viesti
display.setCursor(0, 10);
display.println("Taarataan...");
display.display();

// HX711 init
scale.begin(DOUT, CLK);
delay(1000);

scale.set_scale(calibration_factor);
scale.tare();  // automaattinen taaraus

display.clearDisplay();
display.setCursor(0, 10);
display.println("Valmis");
display.display();
delay(1000);
}

void loop() {
float weight = scale.get_units(5);

display.clearDisplay();

display.setTextSize(1);
display.setCursor(0, 0);
display.println("Puristusvoima:");

display.setTextSize(2);
display.setCursor(0, 16);
display.print(weight, 1);
display.println(" kg");

display.display();

delay(300);
}
