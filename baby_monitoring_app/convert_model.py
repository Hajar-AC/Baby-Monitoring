import tensorflow as tf
import os

input_file = 'retrained_graph.pb'
output_file = 'baby_model.tflite'


if not os.path.exists(input_file):
    print(f"Erreur : Le fichier '{input_file}' est introuvable dans le dossier actuel.")
else:
    try:
        print("Initialisation de la conversion...")

        
        converter = tf.compat.v1.lite.TFLiteConverter.from_frozen_graph(
            graph_def_file=input_file, 
            input_arrays=['Mul'], 
            output_arrays=['final_result']
        )

        
        converter.optimizations = [tf.lite.Optimize.DEFAULT]

        print("Conversion en cours (cela peut prendre 10 à 30 secondes)...")
        tflite_model = converter.convert()

       
        with open(output_file, 'wb') as f:
            f.write(tflite_model)

        print(f"SUCCÈS : Le modèle a été converti et sauvegardé sous : {output_file}")
        print(f"Taille finale : {os.path.getsize(output_file) / (1024*1024):.2f} MB")

    except Exception as e:
        print(f"Une erreur est survenue pendant la conversion : {e}")