//=========== LIBRARIES ===========//
#include <WiFi.h>
#include <HTTPClient.h>
#include "esp_camera.h"
#include <Firebase_ESP_Client.h>
#include "base64.h"
#include <esp_http_server.h>

//========= video code =============//
bool cameraActive = false;

/* ================= WIFI ================= */
#define WIFI_SSID "test"
#define WIFI_PASSWORD "12345678"

/* ================= FIREBASE ================= */
#define API_KEY "AIzaSyAZi-pqVhjCxKllXG_rSY6vWvcFs80AbAo"
#define DATABASE_URL "baby-monitoring-d0bfc-default-rtdb.firebaseio.com"
#define USER_EMAIL "ouma@gmail.com"
#define USER_PASSWORD "12345678"

/* ================= LED ================= */
#define LED_PIN 4  // Flash LED

/* ================= FIREBASE OBJECTS ================= */
FirebaseData fbdo;
FirebaseAuth auth;
FirebaseConfig config;

/* ================= ESP32-CAM AI THINKER PINS ================= */
#define PWDN_GPIO_NUM     32
#define RESET_GPIO_NUM    -1
#define XCLK_GPIO_NUM      0
#define SIOD_GPIO_NUM     26
#define SIOC_GPIO_NUM     27
#define Y9_GPIO_NUM       35
#define Y8_GPIO_NUM       34
#define Y7_GPIO_NUM       39
#define Y6_GPIO_NUM       36
#define Y5_GPIO_NUM       21
#define Y4_GPIO_NUM       19
#define Y3_GPIO_NUM       18
#define Y2_GPIO_NUM        5
#define VSYNC_GPIO_NUM    25
#define HREF_GPIO_NUM     23
#define PCLK_GPIO_NUM     22
httpd_handle_t stream_httpd = NULL;
camera_config_t config_cam; // Global so we can reinit if FB-OVF

//=================== VIDEO code ==============//
#define PART_BOUNDARY "123456789000000000000987654321"
static const char* _STREAM_CONTENT_TYPE = "multipart/x-mixed-replace;boundary=" PART_BOUNDARY;
static const char* _STREAM_BOUNDARY = "\r\n--" PART_BOUNDARY "\r\n";
static const char* _STREAM_PART = "Content-Type: image/jpeg\r\nContent-Length: %u\r\n\r\n";

// =======FONCTION POUR GÉRER LES REQUÊTES OPTIONS (CORS) ======
static esp_err_t options_handler(httpd_req_t *req) {
  // Répondre aux requêtes OPTIONS pour CORS
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");
  httpd_resp_set_hdr(req, "Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  httpd_resp_set_hdr(req, "Access-Control-Allow-Headers", "Content-Type, Authorization, X-Requested-With");
  httpd_resp_set_hdr(req, "Access-Control-Max-Age", "86400"); // 24 heures
  return httpd_resp_send(req, NULL, 0);
}

static esp_err_t stream_handler(httpd_req_t *req) {
  camera_fb_t *fb = NULL;
  esp_err_t res = ESP_OK;
  size_t _jpg_buf_len = 0;
  uint8_t *_jpg_buf = NULL;
  char part_buf[64];

  // === AJOUT DES HEADERS CORS POUR LE STREAM ===
  httpd_resp_set_hdr(req, "Access-Control-Allow-Origin", "*");
  httpd_resp_set_hdr(req, "Access-Control-Allow-Methods", "GET, OPTIONS");
  httpd_resp_set_hdr(req, "Access-Control-Allow-Headers", "Content-Type");
  httpd_resp_set_hdr(req, "Cache-Control", "no-cache, no-store, must-revalidate");
  httpd_resp_set_hdr(req, "Pragma", "no-cache");
  httpd_resp_set_hdr(req, "Expires", "0");
  
  res = httpd_resp_set_type(req, _STREAM_CONTENT_TYPE);
  if (res != ESP_OK) {
    return res;
  }

  int64_t last_frame = esp_timer_get_time();
  
  while (true) {
    if ((esp_timer_get_time() - last_frame) > 60000000) {
      break;
    }
    
    fb = esp_camera_fb_get();
    if (!fb) {
      Serial.println("Echec capture image");
      delay(10);
      continue;
    }

    _jpg_buf_len = fb->len;
    _jpg_buf = fb->buf;

    size_t hlen = snprintf(part_buf, sizeof(part_buf), _STREAM_PART, _jpg_buf_len);
    
    if (httpd_resp_send_chunk(req, part_buf, hlen) != ESP_OK) {
      esp_camera_fb_return(fb);
      break;
    }
    
    if (httpd_resp_send_chunk(req, (const char *)_jpg_buf, _jpg_buf_len) != ESP_OK) {
      esp_camera_fb_return(fb);
      break;
    }
    
    if (httpd_resp_send_chunk(req, _STREAM_BOUNDARY, strlen(_STREAM_BOUNDARY)) != ESP_OK) {
      esp_camera_fb_return(fb);
      break;
    }
    
    esp_camera_fb_return(fb);
    last_frame = esp_timer_get_time();
    delay(30);
  }
  return res;
}

void StartVideoStream() {
  httpd_config_t server_config = HTTPD_DEFAULT_CONFIG();
  server_config.server_port = 81;
  server_config.lru_purge_enable = true;
  server_config.max_open_sockets = 5; // Augmenter pour permettre plusieurs connexions
  
  // === AJOUT DU GESTIONNAIRE POUR LES REQUÊTES OPTIONS ===
  static const httpd_uri_t options_uri = {
    .uri       = "/stream",
    .method    = HTTP_OPTIONS,
    .handler   = options_handler,
    .user_ctx  = NULL
  };
  
  static const httpd_uri_t stream_uri = {
    .uri       = "/stream",
    .method    = HTTP_GET,
    .handler   = stream_handler,
    .user_ctx  = NULL
  };

  if (httpd_start(&stream_httpd, &server_config) == ESP_OK) {
    // Enregistrer d'abord le gestionnaire OPTIONS
    httpd_register_uri_handler(stream_httpd, &options_uri);
    httpd_register_uri_handler(stream_httpd, &stream_uri);
    Serial.println("Serveur video demarre sur le port 81");
    Serial.print("URL du stream: http://");
    Serial.print(WiFi.localIP());
    Serial.println(":81/stream");
  } else {
    Serial.println("Erreur: Impossible de demarrer le serveur video");
  }
}

void stopVideoStream() {
  if (stream_httpd != NULL) {
    httpd_stop(stream_httpd);
    stream_httpd = NULL;
    Serial.println("Serveur video arrete");
  }
  digitalWrite(LED_PIN, LOW);
}

void sendCameraInfoToFirebase() {
  if (Firebase.ready()) {
    String ipAddress = WiFi.localIP().toString();
    if (Firebase.RTDB.setString(&fbdo, "baby_room/network/ip", ipAddress)) {
      Serial.println("IP envoyee a Firebase: " + ipAddress);
    } else {
      Serial.println("Erreur envoi IP: " + fbdo.errorReason());
    }
    
    if (Firebase.RTDB.setInt(&fbdo, "baby_room/network/port", 81)) {
      Serial.println("Port envoye a Firebase: 81");
    } else {
      Serial.println("Erreur envoi port: " + fbdo.errorReason());
    }
    
    String streamUrl = "http://" + WiFi.localIP().toString() + ":81/stream";
    if (Firebase.RTDB.setString(&fbdo, "baby_room/network/stream_url", streamUrl)) {
      Serial.println("URL stream envoyee: " + streamUrl);
    }
    
    Firebase.RTDB.setInt(&fbdo, "baby_room/camera/status", 1);
    Firebase.RTDB.setString(&fbdo, "baby_room/camera/last_seen", String(millis()));
  }
}
//=====================================//

// ================= SETUP =================
void setup() {
  Serial.begin(115200);
  Serial.println("Setup start");

  pinMode(LED_PIN, OUTPUT);
  digitalWrite(LED_PIN, LOW);

  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.print("Connecting to WiFi");
  while (WiFi.status() != WL_CONNECTED) { 
    delay(500); 
    Serial.print("."); 
  }
  Serial.println("\nWiFi connected");
  Serial.print("IP Address: ");
  Serial.println(WiFi.localIP());

  // ================= INIT CAMERA =================
  camera_config_t config_cam;
  
  config_cam.ledc_channel = LEDC_CHANNEL_0;
  config_cam.ledc_timer = LEDC_TIMER_0;
  config_cam.pin_d0 = Y2_GPIO_NUM;
  config_cam.pin_d1 = Y3_GPIO_NUM;
  config_cam.pin_d2 = Y4_GPIO_NUM;
  config_cam.pin_d3 = Y5_GPIO_NUM;
  config_cam.pin_d4 = Y6_GPIO_NUM;
  config_cam.pin_d5 = Y7_GPIO_NUM;
  config_cam.pin_d6 = Y8_GPIO_NUM;
  config_cam.pin_d7 = Y9_GPIO_NUM;
  config_cam.pin_xclk = XCLK_GPIO_NUM;
  config_cam.pin_pclk = PCLK_GPIO_NUM;
  config_cam.pin_vsync = VSYNC_GPIO_NUM;
  config_cam.pin_href = HREF_GPIO_NUM;
  config_cam.pin_sscb_sda = SIOD_GPIO_NUM;
  config_cam.pin_sscb_scl = SIOC_GPIO_NUM;
  config_cam.pin_pwdn = PWDN_GPIO_NUM;
  config_cam.pin_reset = RESET_GPIO_NUM;
  config_cam.xclk_freq_hz = 20000000;
  config_cam.pixel_format = PIXFORMAT_JPEG;
  
  if(psramFound()){
    config_cam.frame_size = FRAMESIZE_SVGA;
    config_cam.jpeg_quality = 12;
    config_cam.fb_count = 2;
    Serial.println("PSRAM found");
  } else {
    config_cam.frame_size = FRAMESIZE_VGA;
    config_cam.jpeg_quality = 12;
    config_cam.fb_count = 1;
  }
  
  esp_err_t err = esp_camera_init(&config_cam);
  if (err != ESP_OK) {
    Serial.printf("Camera init failed with error 0x%x", err);
    return;
  }
  Serial.println("Camera initialized");

  // ================= FIREBASE INIT =================
  config.api_key = API_KEY;
  config.database_url = DATABASE_URL;
  auth.user.email = USER_EMAIL;
  auth.user.password = USER_PASSWORD;
  Firebase.begin(&config, &auth);
  Firebase.reconnectWiFi(true);
  
  Serial.println("Connecting to Firebase...");
  int attempts = 0;
  while (!Firebase.ready() && attempts < 20) {
    delay(500);
    Serial.print(".");
    attempts++;
  }
  Serial.println();
  //============= video code ============//
  // ================= DEMARRER STREAM =================
  Serial.println("Demarrage du serveur stream...");
  
  httpd_config_t server_config = HTTPD_DEFAULT_CONFIG();
  server_config.server_port = 81;
  server_config.lru_purge_enable = true;
  server_config.max_open_sockets = 5; // Augmenter pour permettre plusieurs connexions
  
  // === AJOUT DES GESTIONNAIRES AVEC CORS ===
  static const httpd_uri_t options_uri = {
    .uri       = "/stream",
    .method    = HTTP_OPTIONS,
    .handler   = options_handler,
    .user_ctx  = NULL
  };
  
  static const httpd_uri_t stream_uri = {
    .uri       = "/stream",
    .method    = HTTP_GET,
    .handler   = stream_handler,
    .user_ctx  = NULL
  };

  if (httpd_start(&stream_httpd, &server_config) == ESP_OK) {
    httpd_register_uri_handler(stream_httpd, &options_uri);
    httpd_register_uri_handler(stream_httpd, &stream_uri);
    Serial.println("Serveur stream demarre sur port 81");
    Serial.print("URL: http://");
    Serial.print(WiFi.localIP());
    Serial.println(":81/stream");
  } else {
    Serial.println("Echec du demarrage du serveur");
  }
  //================================//
  
  // ================= ENVOYER INFO A FIREBASE =================
  sendCameraInfoToFirebase();

  Serial.println("Setup complete");
  
}

// ================= LOOP =================
void loop() {
  if (!Firebase.RTDB.getInt(&fbdo, "baby_room/camera/capture_request")) {
    delay(500);
    return;
  }

  if (fbdo.intData() != 1) {
    delay(500);
    return;
  }

  Serial.println("Capture requested");

  digitalWrite(LED_PIN, HIGH);
  delay(80);

  camera_fb_t *fb = esp_camera_fb_get();
  digitalWrite(LED_PIN, LOW);

  if (!fb) {
    Serial.println("Capture failed");
    Firebase.RTDB.setInt(&fbdo, "baby_room/camera/capture_request", 0);
    return;
  }
  String serverIP = "";

if (Firebase.RTDB.getString(&fbdo, "/baby_room/camera/server/ip_adress")) {
  serverIP = fbdo.stringData();

  String url = "http://" + serverIP + ":8000/upload";
  HTTPClient http;
  http.begin(url);
  http.addHeader("Content-Type", "image/jpeg");
  int httpResponseCode = http.POST(fb->buf, fb->len);
  if (httpResponseCode > 0) {
    Serial.println("Image sent to Python server");
  } else {
    Serial.println("HTTP failed");
  }

  http.end();
  esp_camera_fb_return(fb);

  Firebase.RTDB.setInt(&fbdo, "baby_room/camera/capture_request", 0);
  delay(500);

} else {
  Serial.println("Failed to get IP: " + fbdo.errorReason());
}
//=========== video code =============//
  if (Firebase.RTDB.getInt(&fbdo, "/baby_room/camera/isRecording")) {
    if (fbdo.dataType() == "int") {
      int isRecording = fbdo.intData();
      
      if (isRecording == 1 && !cameraActive) {
        Serial.println("Allumage de la Camera !");
        StartVideoStream();
        cameraActive = true;
        sendCameraInfoToFirebase(); // Mettre a jour l'IP au cas ou elle a change
      } 
      else if (isRecording == 0 && cameraActive) {
        Serial.println("Arret de la Camera !");
        stopVideoStream();
        cameraActive = false;
        Firebase.RTDB.setInt(&fbdo, "baby_room/camera/status", 0);
      }
    }
  } else {
    Serial.println("Erreur de lecture Firebase : " + fbdo.errorReason());
  }
  
  // Mettre a jour last_seen periodiquement
  static unsigned long lastUpdate = 0;
  if (millis() - lastUpdate > 30000) {
    if (Firebase.ready()) {
      Firebase.RTDB.setString(&fbdo, "baby_room/camera/last_seen", String(millis()));
    }
    lastUpdate = millis();
  }
  //=================================//
}