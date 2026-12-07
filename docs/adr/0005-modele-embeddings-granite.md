# Modèle d'embeddings local : granite-embedding-small-english-r2

Papers et prompts sont en anglais, comparés par un modèle d'embeddings local, gratuit et sans API externe : `ibm-granite/granite-embedding-small-english-r2` via `fastembed` (ONNX, sans torch, Apache 2.0, dimension 384, sans préfixe requête/document). fastembed ne le normalise pas : le worker normalise lui-même. Lots de 2 textes, car le contexte de 8 192 tokens fait exploser la RAM avec de gros lots d'abstracts longs. Changer de modèle oblige à recalculer tous les embeddings.

## Considered Options

Test de novembre 2026 : 10 modèles, 19 prompts, ~8 700 papers, pertinence jugée à la main sur le top 10.

| Modèle | P@5 | Rappel top 10 | MRR | F1 seuil global | min / 3 000 papers | RAM |
|---|---|---|---|---|---|---|
| **granite-s** | **0,53** | **0,68** | 0,86 | 0,75 | **6,5** | 1,2 Go |
| arctic-embed-l-v2.0 | 0,51 | 0,62 | 0,94 | 0,74 | 62,8 | 2,7 Go |
| bge-base-en-v1.5 | 0,51 | 0,61 | 0,89 | 0,65 | 21,9 | 1,8 Go |
| bge-large-en-v1.5 | 0,51 | 0,62 | 0,87 | 0,76 | 72,4 | 3,7 Go |
| nomic-embed-text-v1.5 | 0,51 | 0,54 | 0,76 | 0,68 | 24,1 | 1,8 Go |
| embeddinggemma-300m | 0,50 | 0,67 | 0,82 | 0,71 | 18,4 | 1,9 Go |
| Qwen3-Embedding-0.6B | 0,50 | 0,62 | 0,89 | 0,78 | 103,1 | 2,5 Go |
| bge-small-en-v1.5 | 0,47 | 0,62 | 0,86 | 0,67 | 7,7 | 0,95 Go |
| arctic-embed-s | 0,47 | 0,56 | 0,77 | 0,67 | 7,1 | 1,4 Go |
| e5-small-v2 | 0,37 | 0,49 | 0,73 | 0,54 | 7,1 | 1,4 Go |

- Les écarts entre les meilleurs modèles sont dans le bruit d'un test de 19 prompts : on prend le moins cher.
- Les prompts courts (« sodium-ion battery cathode materials ») marchent mieux que les longues phrases, pour tous les modèles.
- **Rerankers** (bge-reranker-base, bge-reranker-v2-m3 sur le top 50) : écartés, moins bons que granite-s seul (P@5 0,40 et 0,44), 22 à 77 s par prompt, 3 à 4 Go de RAM.
- **SPECTER2** : non mesuré (OOM au-delà de 6 Go avec torch).
