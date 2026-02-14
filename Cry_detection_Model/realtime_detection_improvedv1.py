import sounddevice as sd
import numpy as np
import time
import queue
import threading
import json
from datetime import datetime
import firebase_admin
from firebase_admin import credentials, db
import librosa
import joblib
import warnings
from collections import Counter

warnings.filterwarnings('ignore')

class ImprovedRealtimeDetector:
    """Version améliorée - Détecte mieux les cris ponctuels"""
    
    def __init__(self, service_account_key='baby-monitoring-d0bfc-firebase-adminsdk-fbsvc-b0ce596116.json'):
        print("Détecteur temps réel amélioré")
        
        # Charger modèles
        self.model_5class = joblib.load('baby_cry_detector_5class.pkl')
        self.model_cry = joblib.load('cry_vs_non_cry_detector.pkl')
        
        with open('baby_cry_config.json', 'r') as f:
            self.config = json.load(f)
        
        # Firebase
        try:
            if not firebase_admin._apps:
                cred = credentials.Certificate(service_account_key)
                firebase_admin.initialize_app(cred, {
                    'databaseURL': 'https://baby-monitoring-d0bfc-default-rtdb.firebaseio.com/'
                })
            self.db_ref = db.reference('/')
            print("Firebase connecté")
        except:
            self.db_ref = None
        
        # Configuration
        self.sample_rate = 16000
        self.buffer_size = int(self.sample_rate * 3)  # 3 secondes
        self.audio_queue = queue.Queue(maxsize=5)
        self.is_recording = False
        self.is_analyzing = False
        
        # Détection améliorée
        self.cry_detections = []  # Détections de cris
        self.last_cry_time = None
        self.cry_threshold = 0.8  # Seuil élevé pour les cris
        self.min_cry_duration = 1  # Au moins 1 analyses de cris
        
        print("Système amélioré prêt!")
    
    def extract_features(self, audio_data):
        """Extraction optimisée"""
        audio_data = audio_data.flatten().astype(np.float32)
        
        # Normalisation
        max_val = np.max(np.abs(audio_data))
        if max_val > 0:
            audio_data = audio_data / max_val
        
        # MFCCs
        mfccs = librosa.feature.mfcc(y=audio_data, sr=self.sample_rate, n_mfcc=40)
        mfccs_mean = np.mean(mfccs, axis=1)
        
        # 194 features
        features = np.zeros(194)
        features[:40] = mfccs_mean
        
        # Remplissage intelligent
        for i in range(1, 5):
            start = i * 40
            end = start + 40
            if end <= 194:
                features[start:end] = mfccs_mean * (0.7 + 0.1 * i)
        
        # Dernières features
        remaining = 194 - (5 * 40)
        if remaining > 0:
            features[5*40:] = np.mean(mfccs_mean)
        
        return features
    
    def analyze_audio_chunk(self, audio_data):
        """Analyse un chunk audio"""
        features = self.extract_features(audio_data)
        features_array = features.reshape(1, -1)
        
        # 1. Cris vs Non-cris
        is_cry = self.model_cry.predict(features_array)[0]
        
        # 2. Catégorie
        category_idx = self.model_5class.predict(features_array)[0]
        category_name = self.config['label_names_5class'][category_idx]
        
        # 3. Probabilité
        try:
            proba = self.model_5class.predict_proba(features_array)[0]
            confidence = float(np.max(proba))
            is_high_confidence = confidence > self.cry_threshold
        except:
            confidence = 0.5
            is_high_confidence = False
        
        result = {
            'is_cry': bool(is_cry == 0),
            'category': category_name,
            'confidence': confidence,
            'high_confidence': is_high_confidence,
            'timestamp': datetime.now().isoformat(),
            'volume': float(np.mean(np.abs(audio_data)))
        }
        
        return result
    
    def detect_cry_pattern(self):
        """Détecte un pattern de cri fiable"""
        if not self.cry_detections:
            return None
        
        # Détections récentes (dernières 10 secondes)
        recent = [d for d in self.cry_detections 
                 if (datetime.now() - datetime.fromisoformat(d['timestamp'])).seconds < 10]
        
        if not recent:
            return None
        
        # Compter les cris fiables
        high_conf_cries = [d for d in recent 
                          if d['is_cry'] and d['high_confidence']]
        
        if len(high_conf_cries) >= self.min_cry_duration:
            # Catégorie dominante parmi les cris
            categories = [d['category'] for d in high_conf_cries]
            most_common = Counter(categories).most_common(1)[0][0]
            
            # Confiance moyenne
            confidences = [d['confidence'] for d in high_conf_cries 
                          if d['category'] == most_common]
            avg_confidence = np.mean(confidences)
            
            return {
                'category': most_common,
                'confidence': avg_confidence,
                'cry_count': len(high_conf_cries),
                'detection_type': 'CRI_FORT'
            }
        
        return None
    
    def send_to_firebase(self, detection_type, data):
        """Envoie à Firebase dans cry_detection (remplace les anciennes données)"""
        if not self.db_ref:
            return False

        try:
            # Récupérer nom de classe
            class_name = data.get('category', 'unknown')

            # Convertir en valeur numérique selon ton config
            if class_name in self.config['label_names_5class']:
                class_value = self.config['label_names_5class'].index(class_name)
            else:
                class_value = -1

            result = {
                'detection_type': detection_type,
                'class_name': class_name,
                'class_value': class_value,
                'confidence': float(data.get('confidence', 0)),
                'cry_count': int(data.get('cry_count', 0)),
                'timestamp': datetime.now().isoformat()
            }

            # Supprimer anciennes données
            self.db_ref.child('cry_detection').delete()

            # Écrire nouvelles données
            self.db_ref.child('cry_detection').set(result)

            print(f"Firebase → {class_name} (val={class_value}) "
                f"{result['confidence']*100:.0f}%")

            return True

        except Exception as e:
            print(f"Firebase error: {e}")
            return False

    
    def audio_callback(self, indata, frames, time, status):
        if self.is_recording:
            self.audio_queue.put(indata.copy())
    
    def analyzer_thread(self, duration=10):
        """Thread d'analyse amélioré"""
        print(f"Analyse en cours ({duration}s)...")
        
        start_time = time.time()
        
        while self.is_analyzing and (time.time() - start_time) < duration:
            try:
                audio_data = self.audio_queue.get(timeout=2)
                
                # Analyse
                result = self.analyze_audio_chunk(audio_data)
                
                # Stockage
                self.cry_detections.append(result)
                
                # Garde seulement 30 dernières détections
                if len(self.cry_detections) > 30:
                    self.cry_detections = self.cry_detections[-30:]
                
                # Affichage
                elapsed = int(time.time() - start_time)
                
                if result['is_cry']:
                    if result['high_confidence']:
                        print(f"[{elapsed:02d}s] CRI: {result['category'][:15]:15} "
                              f"({result['confidence']*100:3.0f}%)")
                    else:
                        print(f"[{elapsed:02d}s] Cri faible: {result['category'][:15]:15}")
                else:
                    print(f"[{elapsed:02d}s] Non-cri: {result['category'][:15]:15}")
                
                # Détection de pattern de cri
                cry_pattern = self.detect_cry_pattern()
                if cry_pattern and cry_pattern['detection_type'] == 'CRI_FORT':
                    if not hasattr(self, 'last_cry_alert') or \
                       (datetime.now() - self.last_cry_alert).seconds > 5:
                        
                        self.send_to_firebase('CRI_DETECTE', cry_pattern)
                        self.last_cry_alert = datetime.now()
                
                time.sleep(0.5)
                
            except queue.Empty:
                continue
            except Exception as e:
                print(f"Erreur: {e}")
        
        # Fin de session
        print("\nRécapitulatif session...")
        
        # Dernière détection de pattern
        final_pattern = self.detect_cry_pattern()
        if final_pattern:
            self.send_to_firebase('SESSION_RESULT', final_pattern)
            print(f"Résultat final: {final_pattern['category']}")
        else:
            self.send_to_firebase('SESSION_RESULT', {
                'category': 'no_cry_detected',
                'confidence': 0,
                'message': 'Aucun cri détecté pendant la session'
            })
            print("ℹAucun cri détecté")
    
    def start_detection(self, duration=10):
        """Démarre la détection"""
        print("\n" + "="*60)
        print("DÉTECTION AMÉLIORÉE - CRIS PONCTUELS")
        print("="*60)
        
        print("\n🎵 Cette version:")
        print("   • Détecte les cris même courts")
        print("   • Seuil élevé (80% de confiance)")
        print("   • Envoie immédiatement à Firebase")
        print("   • Idéal pour vos tests")
        
        print(f"\n Durée: {duration} secondes")
        print("Instructions: Mettez le cri dès que possible")
        
        input("\n Appuyez sur Entrée pour démarrer...")
        
        # Réinitialisation
        self.cry_detections = []
        
        # Firebase
        if self.db_ref:
            self.db_ref.child('session_start').set({
                'start_time': datetime.now().isoformat(),
                'duration': f'{duration}s',
                'version': 'improved'
            })
        
        # Démarrage
        self.is_recording = True
        self.is_analyzing = True
        
        print(f"\n DÉTECTION EN COURS...")
        print("   Mettez le cri MAINTENANT!")
        print("-"*50)
        
        # Thread
        analyzer = threading.Thread(
            target=self.analyzer_thread,
            args=(duration,),
            daemon=True
        )
        analyzer.start()
        
        # Audio stream
        with sd.InputStream(
            samplerate=self.sample_rate,
            channels=1,
            callback=self.audio_callback,
            blocksize=self.buffer_size
        ):
            start_time = time.time()
            
            try:
                while time.time() - start_time < duration:
                    elapsed = int(time.time() - start_time)
                    remaining = duration - elapsed
                    
                    # Barre
                    progress = int((elapsed / duration) * 40)
                    bar = "█" * progress + "░" * (40 - progress)
                    print(f"\r  [{bar}] {elapsed}s/{duration}s", end="")
                    
                    time.sleep(0.1)
                
                print("\n\n Session terminée!")
                
            except KeyboardInterrupt:
                print("\n\n  Interrompu")
        
        # Arrêt
        self.is_recording = False
        self.is_analyzing = False
        time.sleep(1)

def main():
    """Menu principal"""
    print("🎵 SYSTÈME AMÉLIORÉ DE DÉTECTION")
    print("="*50)
    
    detector = ImprovedRealtimeDetector()
    
    while True:
        print("\n" + "-"*40)
        print("MENU AMÉLIORÉ")
        print("-"*40)
        print("1. Test rapide (7 secondes - cri court)")
        print("2. Test normal (10 secondes)")
        print("3. Test long (15 secondes)")
        print("4. Quitter")
        
        choix = input("\nVotre choix (1-4): ").strip()
        
        if choix == "1":
            detector.start_detection(7)
        elif choix == "2":
            detector.start_detection(10)
        elif choix == "3":
            detector.start_detection(15)
        elif choix == "4":
            print("Au revoir!")
            break
        else:
            print("Choix invalide")
        
        replay = input("\nAutre test? (o/n): ").lower()
        if replay != 'o':
            print("Au revoir!")
            break

if __name__ == "__main__":
    main()