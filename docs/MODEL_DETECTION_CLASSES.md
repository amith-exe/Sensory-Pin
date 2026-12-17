# Sensory-Pin Supported Object Detection Classes (COCO-80)

Both vision models bundled in the **Sensory-Pin** mobile app and PC test suite — **YOLOv8 Nano (`yolov8n`)** and **YOLO26 Nano (`yolo26n`)** — are trained on the **Microsoft COCO (*Common Objects in Context*, 80-class)** dataset and read their class mapping from [`mobile_app/assets/labels/coco_labels.txt`](../mobile_app/assets/labels/coco_labels.txt).

> **What does COCO stand for?** **COCO** = **Common Objects in Context** — a large-scale object detection benchmark dataset created by Microsoft containing 80 everyday object categories.

---

## 🧠 Model Inference Specifications

| Parameter | YOLOv8 Nano (`yolov8n.onnx`) | YOLO26 Nano (`yolo26n.onnx`) |
|---|---|---|
| **Dataset / Classes** | COCO 80 Classes (`0–79`) | COCO 80 Classes (`0–79`) |
| **Input Tensor** | `[1, 3, 320, 320]` (RGB, `[0.0–1.0]`, letterboxed) | `[1, 3, 320, 320]` (RGB, `[0.0–1.0]`, letterboxed) |
| **Output Tensor** | `[1, 84, 2100]` (`cx, cy, w, h` + 80 scores) | `[1, 84, 2100]` (`cx, cy, w, h` + 80 scores) |
| **Confidence Threshold** | `0.40` (40%) | `0.40` (40%) |
| **NMS IoU Threshold** | `0.45` (Class-aware, max 25 boxes) | `0.45` (Class-aware, max 25 boxes) |
| **Runtime Engine** | Android ONNX Runtime `1.31.1` / PyTorch | Android ONNX Runtime `1.31.1` / PyTorch |

---

## 🧭 Navigation-Critical Classes (Indoor & Outdoor Hazards)

These are the highest-priority classes for everyday obstacle avoidance with Sensory-Pin:

### 1. People & Mobility / Street Obstacles
| Class ID | Label | Notes |
|---|---|---|
| `0` | `person` | Pedestrians, people standing/walking ahead |
| `1` | `bicycle` | Parked or moving bicycles |
| `2` | `car` | Parked/moving cars |
| `3` | `motorcycle` | Motorbikes / scooters |
| `5` | `bus` | Buses |
| `7` | `truck` | Trucks / vans |
| `9` | `traffic light` | Street crossing traffic signals |
| `10` | `fire hydrant` | Curb/sidewalk tripping hazards |
| `11` | `stop sign` | Street signage |
| `12` | `parking meter` | Sidewalk poles/meters |
| `13` | `bench` | Park / waiting area benches |

### 2. Indoor Furniture & Room Hazards
| Class ID | Label | Notes |
|---|---|---|
| `56` | `chair` | Office, dining, or folding chairs |
| `57` | `couch` | Sofas / couches |
| `58` | `potted plant` | Floor planters & pots |
| `59` | `bed` | Beds |
| `60` | `dining table` | Tables & desks *(best detected when tabletop + legs are visible)* |
| `61` | `toilet` | Restroom fixtures |
| `71` | `sink` | Bathroom / kitchen sinks |
| `72` | `refrigerator` | Large kitchen appliances |

### 3. Personal Items, Bags & Floor Clutter
| Class ID | Label | Notes |
|---|---|---|
| `24` | `backpack` | Bags left on floors/chairs |
| `25` | `umbrella` | Open/closed umbrellas |
| `26` | `handbag` | Purses / bags |
| `28` | `suitcase` | Rolling luggage / tripping hazards |
| `39` | `bottle` | Water bottles |
| `41` | `cup` | Mugs / cups |
| `62` | `tv` | Monitors / televisions |
| `63` | `laptop` | Laptops |
| `66` | `keyboard` | Keyboards |
| `67` | `cell phone` | Smartphones |
| `73` | `book` | Books |

---

## 📋 Complete List of All 80 Supported COCO Classes

| ID | Label | Category | ID | Label | Category |
|---|---|---|---|---|---|
| `0` | `person` | Person | `40` | `wine glass` | Kitchen / Drinkware |
| `1` | `bicycle` | Vehicle | `41` | `cup` | Kitchen / Drinkware |
| `2` | `car` | Vehicle | `42` | `fork` | Kitchen / Utensil |
| `3` | `motorcycle` | Vehicle | `43` | `knife` | Kitchen / Utensil |
| `4` | `airplane` | Vehicle | `44` | `spoon` | Kitchen / Utensil |
| `5` | `bus` | Vehicle | `45` | `bowl` | Kitchen / Dish |
| `6` | `train` | Vehicle | `46` | `banana` | Food |
| `7` | `truck` | Vehicle | `47` | `apple` | Food |
| `8` | `boat` | Vehicle | `48` | `sandwich` | Food |
| `9` | `traffic light` | Outdoor / Street | `49` | `orange` | Food |
| `10` | `fire hydrant` | Outdoor / Street | `50` | `broccoli` | Food |
| `11` | `stop sign` | Outdoor / Street | `51` | `carrot` | Food |
| `12` | `parking meter` | Outdoor / Street | `52` | `hot dog` | Food |
| `13` | `bench` | Outdoor / Furniture | `53` | `pizza` | Food |
| `14` | `bird` | Animal | `54` | `donut` | Food |
| `15` | `cat` | Animal | `55` | `cake` | Food |
| `16` | `dog` | Animal | `56` | `chair` | Indoor Furniture |
| `17` | `horse` | Animal | `57` | `couch` | Indoor Furniture |
| `18` | `sheep` | Animal | `58` | `potted plant` | Indoor / Decor |
| `19` | `cow` | Animal | `59` | `bed` | Indoor Furniture |
| `20` | `elephant` | Animal | `60` | `dining table` | Indoor Furniture |
| `21` | `bear` | Animal | `61` | `toilet` | Indoor Fixture |
| `22` | `zebra` | Animal | `62` | `tv` | Electronics |
| `23` | `giraffe` | Animal | `63` | `laptop` | Electronics |
| `24` | `backpack` | Accessory / Bag | `64` | `mouse` | Electronics |
| `25` | `umbrella` | Accessory | `65` | `remote` | Electronics |
| `26` | `handbag` | Accessory / Bag | `66` | `keyboard` | Electronics |
| `27` | `tie` | Accessory | `67` | `cell phone` | Electronics |
| `28` | `suitcase` | Accessory / Bag | `68` | `microwave` | Appliance |
| `29` | `frisbee` | Sports | `69` | `oven` | Appliance |
| `30` | `skis` | Sports | `70` | `toaster` | Appliance |
| `31` | `snowboard` | Sports | `71` | `sink` | Indoor Fixture |
| `32` | `sports ball` | Sports | `72` | `refrigerator` | Appliance |
| `33` | `kite` | Sports | `73` | `book` | Indoor Object |
| `34` | `baseball bat` | Sports | `74` | `clock` | Indoor Object |
| `35` | `baseball glove` | Sports | `75` | `vase` | Indoor / Decor |
| `36` | `skateboard` | Sports | `76` | `scissors` | Indoor Object |
| `37` | `surfboard` | Sports | `77` | `teddy bear` | Indoor Object |
| `38` | `tennis racket` | Sports | `78` | `hair drier` | Personal Care |
| `39` | `bottle` | Kitchen / Drinkware | `79` | `toothbrush` | Personal Care |

---

## ⚠️ What These Standard Models Do NOT Classify Yet

Standard COCO-80 models do **not** include architectural navigation classes:
* **`wall`** *(planned via ST VL53L5CX 8×8 ToF LiDAR plane detection rather than camera bounding boxes, since flat painted walls lack visual box edges)*
* **`door` / `open_door` / `closed_door`** *(planned via custom fine-tuned `320x320` ONNX model + doorway LiDAR fusion)*
* **`stairs` / `steps` / `curb`** *(planned via custom fine-tuned assistive navigation ONNX model)*
* **`glass` / `glass door`** *(transparent surfaces are better handled using ToF / ultrasonic distance feedback)*
