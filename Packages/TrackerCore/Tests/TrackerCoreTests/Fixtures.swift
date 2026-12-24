// Generated from a real tracker backend response, then anonymised (generic labels, no notes).
// The shapes, ids, times and numbers are real; the wording is not. Do not edit by hand.
enum Fixtures {
    static let scheduleDate = "2026-12-22"
    static let scheduleDay = #"""
[
 {
  "emoji": "😴",
  "gymKey": "",
  "id": 158,
  "isBlock": false,
  "isBookend": true,
  "isGym": false,
  "items": [],
  "label": "11:30 PM–6:30 AM",
  "note": "",
  "tags": [
   {
    "t": "remind",
    "tx": "Reminder"
   }
  ],
  "time": "00:00",
  "title": "Sleep"
 },
 {
  "emoji": "🌄",
  "gymKey": "",
  "id": 159,
  "isBlock": false,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "mr2",
    "label": "Task 1",
    "type": "meal"
   },
   {
    "id": "mr3",
    "label": "Task 2",
    "type": "meal"
   },
   {
    "id": "w_morning",
    "label": "💧 Water 3",
    "macro": "300ml",
    "type": "water"
   }
  ],
  "label": "6:30–6:50 AM",
  "note": "",
  "tags": [],
  "time": "6:30",
  "title": "Morning Routine"
 },
 {
  "emoji": "🏋️",
  "gymKey": "Upper Push",
  "id": 160,
  "isBlock": false,
  "isBookend": false,
  "isGym": true,
  "items": [
   {
    "id": "w_gym",
    "label": "💧 Water 4",
    "macro": "500ml",
    "type": "water"
   }
  ],
  "label": "6:50–7:35 AM",
  "note": "",
  "tags": [],
  "time": "6:50",
  "title": "GYM — Upper Push"
 },
 {
  "emoji": "🧖",
  "gymKey": "",
  "id": 161,
  "isBlock": false,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "sauna1",
    "label": "Task 5",
    "type": "task"
   },
   {
    "id": "sauna2",
    "label": "Task 6",
    "type": "task"
   },
   {
    "id": "sauna3",
    "label": "Task 7",
    "type": "task"
   },
   {
    "id": "sauna4",
    "label": "Task 8",
    "type": "task"
   },
   {
    "id": "sauna5",
    "label": "Task 9",
    "type": "task"
   },
   {
    "id": "w_sauna",
    "label": "💧 Water 10",
    "macro": "300ml",
    "type": "water"
   }
  ],
  "label": "7:35–8:35 AM",
  "note": "",
  "tags": [],
  "time": "7:35",
  "title": "Sauna + Steam"
 },
 {
  "emoji": "🚗",
  "gymKey": "",
  "id": 162,
  "isBlock": false,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "travel2",
    "label": "Task 11",
    "type": "task"
   }
  ],
  "label": "8:35–8:50 AM",
  "note": "",
  "tags": [],
  "time": "8:35",
  "title": "Travel from Gym"
 },
 {
  "emoji": "🌅",
  "gymKey": "",
  "id": 163,
  "isBlock": false,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "b1",
    "label": "Task 12",
    "type": "meal"
   },
   {
    "id": "b_coffee",
    "label": "Task 13",
    "type": "meal"
   },
   {
    "id": "b6",
    "label": "Task 14",
    "type": "supp"
   },
   {
    "id": "b_hair",
    "label": "Task 15",
    "type": "supp"
   },
   {
    "id": "face_am1",
    "label": "Task 16",
    "type": "task"
   },
   {
    "id": "face_am2",
    "label": "Task 17",
    "type": "task"
   },
   {
    "id": "face_am3",
    "label": "Task 18",
    "type": "task"
   },
   {
    "id": "face_am4",
    "label": "Task 19",
    "type": "task"
   },
   {
    "id": "w_breakfast",
    "label": "💧 Water 20",
    "macro": "300ml",
    "type": "water"
   }
  ],
  "label": "8:50–9:50 AM",
  "note": "",
  "tags": [],
  "time": "8:50",
  "title": "Breakfast + Coffee"
 },
 {
  "emoji": "💼",
  "gymKey": "",
  "id": 164,
  "isBlock": true,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "w_work_am",
    "label": "💧 Water 21",
    "macro": "300ml",
    "type": "water"
   }
  ],
  "label": "10:00 AM–12:00 PM",
  "note": "",
  "tags": [],
  "time": "10:00",
  "title": "Work"
 },
 {
  "emoji": "🍗",
  "gymKey": "",
  "id": 165,
  "isBlock": false,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "l1",
    "label": "Task 22",
    "type": "meal"
   },
   {
    "id": "l2",
    "label": "Task 23",
    "type": "meal"
   },
   {
    "id": "l3",
    "label": "Task 24",
    "type": "meal"
   },
   {
    "id": "l4",
    "label": "Task 25",
    "type": "meal"
   },
   {
    "id": "l5_remind",
    "label": "Task 26",
    "readonly": true,
    "type": "task"
   },
   {
    "id": "w_lunch",
    "label": "💧 Water 27",
    "macro": "300ml",
    "type": "water"
   }
  ],
  "label": "12:00–1:00 PM",
  "note": "",
  "tags": [],
  "time": "12:00",
  "title": "Lunch"
 },
 {
  "emoji": "💼",
  "gymKey": "",
  "id": 166,
  "isBlock": true,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "w_work_pm1",
    "label": "💧 Water 28",
    "macro": "300ml",
    "type": "water"
   },
   {
    "id": "w_work_pm2",
    "label": "Task 29",
    "type": "meal"
   },
   {
    "id": "w_work_pm3",
    "label": "💧 Water 30",
    "macro": "300ml",
    "type": "water"
   }
  ],
  "label": "1:00–6:00 PM",
  "note": "",
  "tags": [],
  "time": "13:00",
  "title": "Work"
 },
 {
  "emoji": "🚀",
  "gymKey": "",
  "id": 167,
  "isBlock": false,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "ss1",
    "label": "Task 31",
    "type": "task"
   },
   {
    "id": "w_side",
    "label": "💧 Water 32",
    "macro": "300ml",
    "type": "water"
   }
  ],
  "label": "6:00–8:00 PM",
  "note": "",
  "tags": [],
  "time": "18:00",
  "title": "Side project"
 },
 {
  "emoji": "🍽️",
  "gymKey": "",
  "id": 168,
  "isBlock": false,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "d1",
    "label": "Task 33",
    "type": "meal"
   },
   {
    "id": "d2",
    "label": "Task 34",
    "type": "meal"
   },
   {
    "id": "d3",
    "label": "Task 35",
    "type": "meal"
   },
   {
    "id": "d4",
    "label": "Task 36",
    "type": "supp"
   },
   {
    "id": "supp1",
    "label": "Task 37",
    "type": "supp"
   },
   {
    "id": "w_dinner",
    "label": "💧 Water 38",
    "macro": "300ml",
    "type": "water"
   }
  ],
  "label": "8:00–10:00 PM",
  "note": "",
  "tags": [],
  "time": "20:00",
  "title": "Dinner"
 },
 {
  "emoji": "🌙",
  "gymKey": "",
  "id": 169,
  "isBlock": false,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "pb1",
    "label": "Task 39",
    "type": "meal"
   },
   {
    "id": "pbfr1",
    "label": "Task 40",
    "type": "task"
   },
   {
    "id": "pb2",
    "label": "Task 41",
    "type": "supp"
   },
   {
    "id": "w_preBed",
    "label": "💧 Water 42",
    "macro": "200ml",
    "type": "water"
   }
  ],
  "label": "10:00–11:00 PM",
  "note": "",
  "tags": [
   {
    "t": "remind",
    "tx": "Reminder"
   }
  ],
  "time": "22:00",
  "title": "Pre-Bed"
 },
 {
  "emoji": "🌑",
  "gymKey": "",
  "id": 170,
  "isBlock": false,
  "isBookend": false,
  "isGym": false,
  "items": [],
  "label": "11:00 PM–12:00 AM",
  "note": "",
  "tags": [],
  "time": "23:00",
  "title": "Wind Down"
 },
 {
  "emoji": "😴",
  "gymKey": "",
  "id": 171,
  "isBlock": false,
  "isBookend": false,
  "isGym": false,
  "items": [
   {
    "id": "sl1",
    "label": "Task 43",
    "type": "task"
   }
  ],
  "label": "11:30 PM–6:30 AM",
  "note": "",
  "tags": [
   {
    "t": "remind",
    "tx": "Reminder"
   }
  ],
  "time": "24:00",
  "title": "Sleep"
 }
]
"""#
    static let gymPlans = #"""
{
 "Cardio + Core": {
  "cardio": null,
  "cardio2": null,
  "exercises": [
   {
    "id": "acm2",
    "name": "Abdominal Crunch Machine",
    "reps": 15,
    "sets": 3,
    "unit": "kg",
    "weight": 50
   },
   {
    "id": "plank",
    "name": "Plank",
    "reps": 45,
    "sets": 3,
    "unit": "sec",
    "weight": 0
   },
   {
    "id": "le",
    "name": "Leg Extension",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 46.24
   }
  ],
  "note": "Rest between sets.",
  "title": "Plan"
 },
 "Lower (Legs)": {
  "cardio": {
   "defaultVal": 1500,
   "id": "cardio",
   "name": "Rowing",
   "target": "1500m",
   "unit": "m"
  },
  "exercises": [
   {
    "id": "lp",
    "name": "Leg Press",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 45
   },
   {
    "id": "le",
    "name": "Leg Extension",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 46.24
   },
   {
    "id": "slc",
    "name": "Seated Leg Curl",
    "reps": 12,
    "sets": 3,
    "unit": "kg",
    "weight": 25
   },
   {
    "id": "acm",
    "name": "Abdominal Crunch Machine",
    "reps": 15,
    "sets": 3,
    "unit": "kg",
    "weight": 50
   },
   {
    "id": "sq",
    "name": "Squat (build carefully)",
    "reps": 10,
    "sets": 3,
    "unit": "kg",
    "weight": 10
   }
  ],
  "note": "Rest between sets.",
  "title": "Plan"
 },
 "Upper Pull": {
  "cardio": null,
  "exercises": [
   {
    "id": "ld",
    "name": "Lat Pulldown",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 32
   },
   {
    "id": "ilr",
    "name": "Iso Lateral Row Machine",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 20
   },
   {
    "id": "be",
    "name": "Back Extension",
    "reps": 15,
    "sets": 3,
    "unit": "kg",
    "weight": 50
   },
   {
    "id": "bc",
    "name": "Biceps Curl",
    "reps": 12,
    "sets": 3,
    "unit": "kg",
    "weight": 20
   },
   {
    "id": "le",
    "name": "Leg Extension",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 46.24
   }
  ],
  "note": "Rest between sets.",
  "title": "Plan"
 },
 "Upper Push": {
  "cardio": null,
  "exercises": [
   {
    "id": "cp",
    "name": "Chest Converging Press",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 32
   },
   {
    "id": "pf",
    "name": "Pec Fly",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 35
   },
   {
    "id": "csp",
    "name": "Overhead Press",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 28
   },
   {
    "id": "te",
    "name": "Triceps Press",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 38.75
   },
   {
    "id": "le",
    "name": "Leg Extension",
    "reps": 10,
    "sets": 4,
    "unit": "kg",
    "weight": 46.24
   }
  ],
  "note": "Rest between sets.",
  "title": "Plan"
 }
}
"""#
    static let checks = #"""
{
 "b1": {
  "done": true,
  "timestamp": "03:05"
 },
 "b_coffee": {
  "done": true,
  "timestamp": "03:05"
 },
 "d1": {
  "done": true,
  "timestamp": "03:05"
 },
 "d2": {
  "done": true,
  "timestamp": "03:05"
 },
 "face_am1": {
  "done": true,
  "timestamp": "03:05"
 },
 "face_am2": {
  "done": true,
  "timestamp": "03:05"
 },
 "face_am3": {
  "done": true,
  "timestamp": "03:05"
 },
 "l1": {
  "done": true,
  "timestamp": "03:05"
 },
 "l2": {
  "done": true,
  "timestamp": "03:05"
 },
 "supp1": {
  "done": true,
  "timestamp": "03:05"
 },
 "mr2": {
  "done": true,
  "timestamp": "03:05"
 },
 "mr3": {
  "done": true,
  "timestamp": "03:05"
 },
 "pb1": {
  "done": true,
  "timestamp": "03:05"
 },
 "sauna2": {
  "done": true,
  "timestamp": "03:05"
 },
 "sauna3": {
  "done": true,
  "timestamp": "03:05"
 },
 "sauna4": {
  "done": true,
  "timestamp": "03:05"
 },
 "sl1": {
  "done": true,
  "timestamp": "03:05"
 },
 "travel2": {
  "done": true,
  "timestamp": "03:05"
 },
 "w_dinner": {
  "done": true,
  "timestamp": "03:05"
 },
 "w_lunch": {
  "done": true,
  "timestamp": "03:05"
 },
 "w_morning": {
  "done": true,
  "timestamp": "03:05"
 },
 "w_preBed": {
  "done": true,
  "timestamp": "03:05"
 },
 "w_side": {
  "done": true,
  "timestamp": "03:05"
 },
 "w_work_am": {
  "done": true,
  "timestamp": "03:05"
 },
 "w_work_pm1": {
  "done": true,
  "timestamp": "03:05"
 },
 "w_work_pm2": {
  "done": true,
  "timestamp": "03:05"
 }
}
"""#
    static let gymDay = #"""
{
 "cardio": {},
 "notes": {},
 "sets": {
  "cp_0": {
   "done": true,
   "isPR": true,
   "planReps": 10,
   "planWeight": 32,
   "reps": 12,
   "unit": "kg",
   "weight": 32
  },
  "cp_1": {
   "done": true,
   "isPR": false,
   "planReps": 10,
   "planWeight": 32,
   "reps": 10,
   "unit": "kg",
   "weight": 32
  },
  "cp_2": {
   "done": true,
   "isPR": false,
   "planReps": 10,
   "planWeight": 32,
   "reps": 10,
   "unit": "kg",
   "weight": 32
  },
  "cp_3": {
   "done": true,
   "isPR": false,
   "planReps": 10,
   "planWeight": 32,
   "reps": 10,
   "unit": "kg",
   "weight": 32
  },
  "csp_0": {
   "done": true,
   "isPR": true,
   "planReps": 10,
   "planWeight": 28,
   "reps": 12,
   "unit": "kg",
   "weight": 28
  },
  "csp_1": {
   "done": true,
   "isPR": false,
   "planReps": 10,
   "planWeight": 28,
   "reps": 10,
   "unit": "kg",
   "weight": 28
  },
  "csp_2": {
   "done": true,
   "isPR": false,
   "planReps": 10,
   "planWeight": 28,
   "reps": 10,
   "unit": "kg",
   "weight": 28
  },
  "csp_3": {
   "done": true,
   "isPR": false,
   "planReps": 10,
   "planWeight": 28,
   "reps": 10,
   "unit": "kg",
   "weight": 28
  },
  "pf_0": {
   "done": true,
   "isPR": true,
   "planReps": 10,
   "planWeight": 35,
   "reps": 12,
   "unit": "kg",
   "weight": 35
  },
  "pf_1": {
   "done": true,
   "isPR": false,
   "planReps": 10,
   "planWeight": 35,
   "reps": 10,
   "unit": "kg",
   "weight": 35
  },
  "pf_2": {
   "done": true,
   "isPR": false,
   "planReps": 10,
   "planWeight": 35,
   "reps": 10,
   "unit": "kg",
   "weight": 35
  },
  "pf_3": {
   "done": true,
   "isPR": false,
   "planReps": 10,
   "planWeight": 35,
   "reps": 10,
   "unit": "kg",
   "weight": 35
  }
 }
}
"""#
    static let stats = #"""
{
 "consistency": {
  "activeDays": 14,
  "avgPerDay": 26.4,
  "byType": {
   "meal": 134,
   "supp": 22,
   "task": 128,
   "water": 86
  },
  "byWeekday": [
   {
    "count": 44,
    "dow": 0,
    "perActiveDay": 22
   },
   {
    "count": 52,
    "dow": 1,
    "perActiveDay": 26
   },
   {
    "count": 60,
    "dow": 2,
    "perActiveDay": 30
   },
   {
    "count": 52,
    "dow": 3,
    "perActiveDay": 26
   },
   {
    "count": 44,
    "dow": 4,
    "perActiveDay": 22
   },
   {
    "count": 52,
    "dow": 5,
    "perActiveDay": 26
   },
   {
    "count": 66,
    "dow": 6,
    "perActiveDay": 33
   }
  ],
  "total": 370
 },
 "range": {
  "days": 14,
  "from": "2026-12-11",
  "to": "2026-12-24"
 },
 "strength": {
  "exercises": [
   {
    "currentReps": 10,
    "currentWeight": 32,
    "id": "cp",
    "lastDate": "2026-12-22",
    "maxWeight": 32,
    "name": "Chest Converging Press",
    "sessions": 4
   },
   {
    "currentReps": 10,
    "currentWeight": 28,
    "id": "csp",
    "lastDate": "2026-12-22",
    "maxWeight": 28,
    "name": "Overhead Press",
    "sessions": 4
   },
   {
    "currentReps": 10,
    "currentWeight": 35,
    "id": "pf",
    "lastDate": "2026-12-22",
    "maxWeight": 35,
    "name": "Pec Fly",
    "sessions": 4
   },
   {
    "currentReps": 15,
    "currentWeight": 50,
    "id": "be",
    "lastDate": "2026-12-20",
    "maxWeight": 50,
    "name": "Back Extension",
    "sessions": 3
   },
   {
    "currentReps": 10,
    "currentWeight": 20,
    "id": "ilr",
    "lastDate": "2026-12-20",
    "maxWeight": 20,
    "name": "Iso Lateral Row Machine",
    "sessions": 3
   },
   {
    "currentReps": 10,
    "currentWeight": 32,
    "id": "ld",
    "lastDate": "2026-12-20",
    "maxWeight": 32,
    "name": "Lat Pulldown",
    "sessions": 3
   }
  ],
  "prs": 6,
  "recentPRs": [
   {
    "date": "2026-12-22",
    "exercise": "Chest Converging Press",
    "reps": 12,
    "unit": "kg",
    "weight": 32
   },
   {
    "date": "2026-12-22",
    "exercise": "Overhead Press",
    "reps": 12,
    "unit": "kg",
    "weight": 28
   },
   {
    "date": "2026-12-22",
    "exercise": "Pec Fly",
    "reps": 12,
    "unit": "kg",
    "weight": 35
   },
   {
    "date": "2026-12-20",
    "exercise": "Back Extension",
    "reps": 17,
    "unit": "kg",
    "weight": 50
   },
   {
    "date": "2026-12-20",
    "exercise": "Iso Lateral Row Machine",
    "reps": 12,
    "unit": "kg",
    "weight": 20
   },
   {
    "date": "2026-12-20",
    "exercise": "Lat Pulldown",
    "reps": 12,
    "unit": "kg",
    "weight": 32
   }
  ],
  "totalSets": 70,
  "volumeByWeek": [
   {
    "volume": 0,
    "weekStart": "2026-11-02"
   },
   {
    "volume": 0,
    "weekStart": "2026-11-09"
   },
   {
    "volume": 0,
    "weekStart": "2026-11-16"
   },
   {
    "volume": 0,
    "weekStart": "2026-11-23"
   },
   {
    "volume": 0,
    "weekStart": "2026-11-30"
   },
   {
    "volume": 8130,
    "weekStart": "2026-12-07"
   },
   {
    "volume": 16464,
    "weekStart": "2026-12-14"
   },
   {
    "volume": 3990,
    "weekStart": "2026-12-21"
   }
  ]
 },
 "water": {
  "avgCount": 0,
  "bestStreak": 0,
  "daysHitTarget": 0,
  "daysLogged": 0,
  "target": 10
 },
 "weight": {
  "change": -1.4,
  "latest": {
   "date": "2026-12-24",
   "weight": 79.6
  },
  "series": [
   {
    "date": "2026-12-11",
    "weight": 80.9
   },
   {
    "date": "2026-12-12",
    "weight": 80.8
   },
   {
    "date": "2026-12-13",
    "weight": 80.7
   },
   {
    "date": "2026-12-14",
    "weight": 80.6
   },
   {
    "date": "2026-12-15",
    "weight": 80.5
   },
   {
    "date": "2026-12-16",
    "weight": 80.4
   },
   {
    "date": "2026-12-17",
    "weight": 80.3
   },
   {
    "date": "2026-12-18",
    "weight": 80.2
   },
   {
    "date": "2026-12-19",
    "weight": 80.1
   },
   {
    "date": "2026-12-20",
    "weight": 80
   },
   {
    "date": "2026-12-21",
    "weight": 79.9
   },
   {
    "date": "2026-12-22",
    "weight": 79.8
   },
   {
    "date": "2026-12-23",
    "weight": 79.7
   },
   {
    "date": "2026-12-24",
    "weight": 79.6
   }
  ],
  "start": {
   "date": "2026-12-10",
   "weight": 81
  }
 },
 "workouts": {
  "byWeek": [
   {
    "count": 0,
    "weekStart": "2026-11-02"
   },
   {
    "count": 0,
    "weekStart": "2026-11-09"
   },
   {
    "count": 0,
    "weekStart": "2026-11-16"
   },
   {
    "count": 0,
    "weekStart": "2026-11-23"
   },
   {
    "count": 0,
    "weekStart": "2026-11-30"
   },
   {
    "count": 2,
    "weekStart": "2026-12-07"
   },
   {
    "count": 4,
    "weekStart": "2026-12-14"
   },
   {
    "count": 1,
    "weekStart": "2026-12-21"
   }
  ],
  "daysSinceLast": 2,
  "lastWeek": 4,
  "lastWorkoutDate": "2026-12-22",
  "streak": 15,
  "thisWeek": 1
 }
}
"""#
    static let todos = #"""
[
 {
  "createdAt": "2026-12-24T03:05:46.177Z",
  "done": false,
  "doneAt": null,
  "due": "2026-12-18",
  "id": 1,
  "notes": "",
  "priority": "high",
  "source": "app",
  "title": "Call plumber"
 },
 {
  "createdAt": "2026-12-24T03:05:46.192Z",
  "done": false,
  "doneAt": null,
  "due": "2026-12-30",
  "id": 2,
  "notes": "",
  "priority": "normal",
  "source": "app",
  "title": "Renew car insurance"
 },
 {
  "createdAt": "2026-12-24T03:05:46.210Z",
  "done": false,
  "doneAt": null,
  "due": null,
  "id": 3,
  "notes": "",
  "priority": "low",
  "source": "app",
  "title": "Book dentist"
 }
]
"""#
    static let weightHistory = #"""
[
 {
  "date": "2026-12-10",
  "id": 1,
  "weight": 81
 },
 {
  "date": "2026-12-11",
  "id": 2,
  "weight": 80.9
 },
 {
  "date": "2026-12-12",
  "id": 3,
  "weight": 80.8
 },
 {
  "date": "2026-12-13",
  "id": 4,
  "weight": 80.7
 },
 {
  "date": "2026-12-14",
  "id": 5,
  "weight": 80.6
 },
 {
  "date": "2026-12-15",
  "id": 6,
  "weight": 80.5
 },
 {
  "date": "2026-12-16",
  "id": 7,
  "weight": 80.4
 },
 {
  "date": "2026-12-17",
  "id": 8,
  "weight": 80.3
 },
 {
  "date": "2026-12-18",
  "id": 9,
  "weight": 80.2
 },
 {
  "date": "2026-12-19",
  "id": 10,
  "weight": 80.1
 },
 {
  "date": "2026-12-20",
  "id": 11,
  "weight": 80
 },
 {
  "date": "2026-12-21",
  "id": 12,
  "weight": 79.9
 },
 {
  "date": "2026-12-22",
  "id": 13,
  "weight": 79.8
 },
 {
  "date": "2026-12-23",
  "id": 14,
  "weight": 79.7
 },
 {
  "date": "2026-12-24",
  "id": 15,
  "weight": 79.6
 }
]
"""#
    static let log = #"""
[
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 477,
  "label": "Task 43",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 476,
  "label": "💧 Water 42",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 475,
  "label": "Task 39",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 474,
  "label": "💧 Water 38",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 473,
  "label": "Task 37",
  "timestamp": "03:05 24 Dec",
  "type": "supp"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 472,
  "label": "Task 34",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 471,
  "label": "Task 33",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 470,
  "label": "💧 Water 32",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 469,
  "label": "Task 29",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 468,
  "label": "💧 Water 28",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 467,
  "label": "💧 Water 27",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 466,
  "label": "Task 23",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 465,
  "label": "Task 22",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 464,
  "label": "💧 Water 21",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 463,
  "label": "Task 18",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 462,
  "label": "Task 17",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 461,
  "label": "Task 16",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 460,
  "label": "Task 13",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 459,
  "label": "Task 12",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 458,
  "label": "Task 11",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 457,
  "label": "Task 8",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 456,
  "label": "Task 7",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 455,
  "label": "Task 6",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 454,
  "label": "💧 Water 3",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 453,
  "label": "Task 2",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-24",
  "dow": 3,
  "id": 452,
  "label": "Task 13",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 451,
  "label": "Task 43",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 450,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 449,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 448,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 447,
  "label": "Task 39",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 446,
  "label": "💧 Water 38",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 445,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 444,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 443,
  "label": "💧 Water 32",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 442,
  "label": "💧 Water 30",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 441,
  "label": "Task 29",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 440,
  "label": "💧 Water 28",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 439,
  "label": "Task 24",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 438,
  "label": "Task 23",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 437,
  "label": "Task 22",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 436,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 435,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 434,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 433,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 432,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 431,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 430,
  "label": "Task 18",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 429,
  "label": "Task 17",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 428,
  "label": "Task 16",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 427,
  "label": "Task 15",
  "timestamp": "03:05 24 Dec",
  "type": "supp"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 426,
  "label": "Task 14",
  "timestamp": "03:05 24 Dec",
  "type": "supp"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 425,
  "label": "Task 13",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 424,
  "label": "💧 Water 3",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 423,
  "label": "Task 2",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-23",
  "dow": 2,
  "id": 422,
  "label": "Task 13",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 421,
  "label": "Overhead Press — Set 4: 10 reps @ 28kg",
  "timestamp": "03:05 24 Dec",
  "type": "gym"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 420,
  "label": "Overhead Press — Set 3: 10 reps @ 28kg",
  "timestamp": "03:05 24 Dec",
  "type": "gym"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 419,
  "label": "Overhead Press — Set 2: 10 reps @ 28kg",
  "timestamp": "03:05 24 Dec",
  "type": "gym"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 418,
  "label": "Overhead Press — Set 1: 12 reps @ 28kg 🏆 PR — 12 reps!",
  "timestamp": "03:05 24 Dec",
  "type": "pr"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 417,
  "label": "Pec Fly — Set 4: 10 reps @ 35kg",
  "timestamp": "03:05 24 Dec",
  "type": "gym"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 416,
  "label": "Pec Fly — Set 3: 10 reps @ 35kg",
  "timestamp": "03:05 24 Dec",
  "type": "gym"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 415,
  "label": "Pec Fly — Set 2: 10 reps @ 35kg",
  "timestamp": "03:05 24 Dec",
  "type": "gym"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 414,
  "label": "Pec Fly — Set 1: 12 reps @ 35kg 🏆 PR — 12 reps!",
  "timestamp": "03:05 24 Dec",
  "type": "pr"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 413,
  "label": "Chest Converging Press — Set 4: 10 reps @ 32kg",
  "timestamp": "03:05 24 Dec",
  "type": "gym"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 412,
  "label": "Chest Converging Press — Set 3: 10 reps @ 32kg",
  "timestamp": "03:05 24 Dec",
  "type": "gym"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 411,
  "label": "Chest Converging Press — Set 2: 10 reps @ 32kg",
  "timestamp": "03:05 24 Dec",
  "type": "gym"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 410,
  "label": "Chest Converging Press — Set 1: 12 reps @ 32kg 🏆 PR — 12 reps!",
  "timestamp": "03:05 24 Dec",
  "type": "pr"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 409,
  "label": "Task 43",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 408,
  "label": "💧 Water 42",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 407,
  "label": "Task 39",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 406,
  "label": "💧 Water 38",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 405,
  "label": "Task 37",
  "timestamp": "03:05 24 Dec",
  "type": "supp"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 404,
  "label": "Task 34",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 403,
  "label": "Task 33",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 402,
  "label": "💧 Water 32",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 401,
  "label": "Task 29",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 400,
  "label": "💧 Water 28",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 399,
  "label": "💧 Water 27",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 398,
  "label": "Task 23",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 397,
  "label": "Task 22",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 396,
  "label": "💧 Water 21",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 395,
  "label": "Task 18",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 394,
  "label": "Task 17",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 393,
  "label": "Task 16",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 392,
  "label": "Task 13",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 391,
  "label": "Task 12",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 390,
  "label": "Task 11",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 389,
  "label": "Task 8",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 388,
  "label": "Task 7",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 387,
  "label": "Task 6",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 386,
  "label": "💧 Water 3",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 385,
  "label": "Task 2",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-22",
  "dow": 1,
  "id": 384,
  "label": "Task 13",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 383,
  "label": "Task 43",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 382,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 381,
  "label": "Task 39",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 380,
  "label": "💧 Water 38",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 379,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 378,
  "label": "Logged item",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 377,
  "label": "💧 Water 32",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 376,
  "label": "Task 29",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 375,
  "label": "💧 Water 28",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 374,
  "label": "💧 Water 27",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 373,
  "label": "Task 23",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 372,
  "label": "Task 22",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 371,
  "label": "💧 Water 21",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 370,
  "label": "Task 18",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 369,
  "label": "Task 17",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 368,
  "label": "Task 16",
  "timestamp": "03:05 24 Dec",
  "type": "task"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 367,
  "label": "Task 15",
  "timestamp": "03:05 24 Dec",
  "type": "supp"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 366,
  "label": "Task 14",
  "timestamp": "03:05 24 Dec",
  "type": "supp"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 365,
  "label": "Task 13",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 364,
  "label": "💧 Water 3",
  "timestamp": "03:05 24 Dec",
  "type": "water"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 363,
  "label": "Task 2",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 },
 {
  "date": "2026-12-21",
  "dow": 0,
  "id": 362,
  "label": "Task 13",
  "timestamp": "03:05 24 Dec",
  "type": "meal"
 }
]
"""#
}
