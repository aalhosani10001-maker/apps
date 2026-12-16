import Foundation
import HealthKit

struct WeightEntry: Codable, Equatable, Identifiable {
    var id = UUID()
    var date = Date()
    var kg: Double
    var fat: Double?
    var fromHealth: Bool?
}

struct Pause: Codable, Equatable {
    var start: Date
    var end: Date?
}

struct Workout: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: WorkoutKind
    var start: Date
    var seconds: Double
    var steps: Int
    var meters: Double
    var kcal: Double
    /// ما يُضاف على حرق خطوات اليوم (حتى لا يُحسب المشي مرتين)
    var extra: Double
    var source: String?
}

enum WorkoutKind: String, Codable, CaseIterable, Identifiable {
    case walkOut, walkIn, runOut, runIn, bikeOut, bikeIn, stairs, strength, football, elliptical, stretch, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .walkOut: "مشي خارجي"
        case .walkIn: "مشي داخلي"
        case .runOut: "جري خارجي"
        case .runIn: "جري داخلي"
        case .bikeOut: "دراجة خارجية"
        case .bikeIn: "دراجة ثابتة"
        case .stairs: "صعود الدرج"
        case .strength: "تمارين القوة"
        case .football: "كرة قدم"
        case .elliptical: "جهاز بيضاوي"
        case .stretch: "إطالة"
        case .other: "تمرين حر"
        }
    }

    var icon: String {
        switch self {
        case .walkOut: "figure.walk"
        case .walkIn: "figure.walk.motion"
        case .runOut, .runIn: "figure.run"
        case .bikeOut: "figure.outdoor.cycle"
        case .bikeIn: "figure.indoor.cycle"
        case .stairs: "figure.stairs"
        case .strength: "figure.strengthtraining.traditional"
        case .football: "figure.soccer"
        case .elliptical: "figure.elliptical"
        case .stretch: "figure.flexibility"
        case .other: "figure.mixed.cardio"
        }
    }

    /// شدة التمرين التقريبية (مضاعف الراحة)
    var met: Double {
        switch self {
        case .walkOut, .walkIn: 3.5
        case .runOut, .runIn: 8.3
        case .bikeOut: 6.8
        case .bikeIn: 6
        case .stairs: 7
        case .strength: 4.5
        case .football: 7
        case .elliptical: 5
        case .stretch: 2.3
        case .other: 4.5
        }
    }

    var indoor: Bool { [.walkIn, .runIn, .bikeIn, .stairs, .strength, .elliptical, .stretch, .other].contains(self) }
    var countsSteps: Bool { [.walkOut, .walkIn, .runOut, .runIn, .stairs].contains(self) }

    var health: HKWorkoutActivityType {
        switch self {
        case .walkOut, .walkIn: .walking
        case .runOut, .runIn: .running
        case .bikeOut, .bikeIn: .cycling
        case .stairs: .stairClimbing
        case .strength: .traditionalStrengthTraining
        case .football: .soccer
        case .elliptical: .elliptical
        case .stretch: .flexibility
        case .other: .other
        }
    }

    init(_ t: HKWorkoutActivityType, indoor: Bool) {
        switch t {
        case .walking, .hiking: self = indoor ? .walkIn : .walkOut
        case .running: self = indoor ? .runIn : .runOut
        case .cycling: self = indoor ? .bikeIn : .bikeOut
        case .stairClimbing, .stairs, .stepTraining: self = .stairs
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining: self = .strength
        case .soccer: self = .football
        case .elliptical: self = .elliptical
        case .flexibility, .yoga, .cooldown: self = .stretch
        default: self = .other
        }
    }

    /// الحرق الصافي وما يزيد منه على تقدير خطوات اليوم
    func energy(seconds: Double, meters: Double, floors: Int, kg: Double) -> (kcal: Double, extra: Double) {
        let counted = DayRecord(date: .now, floors: floors, meters: meters).estimate(kg)
        if countsSteps, meters > 50 || floors > 2 {
            let run = [.runOut, .runIn].contains(self)
            let total = run ? kg * 0.95 * meters / 1000 : counted
            return (total, max(0, total - counted))
        }
        let total = (met - 1) * kg * seconds / 3600
        return (total, total)
    }
}
