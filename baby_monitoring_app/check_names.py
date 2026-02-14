import tensorflow as tf

model_path = 'retrained_graph.pb'

with tf.io.gfile.GFile(model_path, "rb") as f:
    graph_def = tf.compat.v1.GraphDef()
    graph_def.ParseFromString(f.read())


    nodes = [node.name for node in graph_def.node]
    print("--- PREMIERS NŒUDS (Input possible) ---")
    print(nodes[:10])
    print("\n--- DERNIERS NŒUDS (Output possible) ---")
    print(nodes[-10:])