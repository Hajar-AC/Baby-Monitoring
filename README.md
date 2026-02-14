# Smart Baby Monitoring System (IoT + Edge AI)

This project is a complete smart baby monitoring system combining:

Baby cry detection using Machine Learning (XGBoost)  
Motion detection using ESP32-CAM + Python server  
Environmental monitoring (temperature, humidity, gas) using ESP32  
Web application for real-time monitoring  
Firebase for data storage and alerts  

---

# System Modules

## Cry Detection Model
Location: `Cry_detection_Model/`

- Real-time audio capture  
- Cry / Non-cry detection  
- Cry classification (5 classes)  
- 194 audio features (MFCC, spectral, energy)  
- XGBoost model  
- Firebase integration  

Tested on PC due to microphone compatibility issues on Raspberry Pi.

---

## Motion Detection (ESP32-CAM)
Location: `esp32CAM_firebase_PythonServer/`

- Camera-based monitoring  
- Image transmission to Python server  
- Movement detection  
- Firebase alerts  

---

## Environmental Monitoring (ESP32)
Location: `esp32_mq135_dht_firebase_wifi/`

Sensors:
- MQ135 (air quality)  
- DHT (temperature & humidity)  

Data sent to Firebase in real time.

---

## Web Application
Location: `baby_monitoring_app/`

Features:
- Real-time cry detection display  
- Motion alerts  
- Sensor data visualization  
- Firebase synchronization  

---

## AI Architecture

| Module | Input | Model | Platform |
|--------|------|-------|----------|
Cry detection | Audio | XGBoost | PC |
Motion detection | Images | Computer Vision | ESP32-CAM + Python |
Environment | Sensors | IoT rules | ESP32 |

---

# Installation

```bash
git clone https://github.com/Hajar-AC/Baby-Monitoring.git
cd Baby-Monitoring
pip install -r requirements.txt
```

---

# ▶Running the Modules

## Cry detection

```bash
cd Cry_detection_Model
python realtime_detection_improvedv1.py
```

## Web app

```bash
cd baby_monitoring_app
python app.py
```

## Python server for ESP32-CAM

```bash
cd esp32CAM_firebase_PythonServer
python server.py
```

---

# Firebase

All modules send data to Firebase:

- cry detections  
- motion alerts  
- temperature & humidity  
- air quality  

---

# Future Improvements

- Full cry detection on Raspberry Pi  
- Mobile notifications  
- CNN/LSTM audio models  
- Dataset expansion  

---

# Author

Smart Baby Monitoring System – IoT + Edge AI + Multimodal Detection
