import Foundation

enum OkOkBodyCompositionCalculator {
    /// Calculates BMI, BMR, and (when impedance > 0 or GATT composition is provided) all 12 OKOK BIA metrics.
    static func compute(
        weightKg: Double,
        impedanceOhm: Double?,
        profile: UserProfile,
        directFatPercent: Double? = nil,
        directWaterPercent: Double? = nil,
        directMusclePercent: Double? = nil,
        directBmrKcal: Int? = nil,
        directVisceralFat: Double? = nil,
        directBoneKg: Double? = nil
    ) -> BodyComposition {
        let h = max(100.0, min(230.0, profile.heightCm))
        let w = max(2.0, min(300.0, weightKg))
        let age = max(6, min(99, profile.age))
        let isMale = profile.isMale
        let sexFactor = isMale ? 1.0 : 0.0

        let heightMeters = h / 100.0
        let bmi = round1(w / (heightMeters * heightMeters))

        let calculatedBmr: Int = {
            if let bmr = directBmrKcal, bmr > 300 {
                return bmr
            }
            let raw = isMale
                ? (66.0 + (w * 13.7) + (h * 5.0) - (Double(age) * 6.8))
                : (655.0 + (w * 9.6) + (h * 1.8) - (Double(age) * 4.7))
            return max(500, Int(raw.rounded()))
        }()

        // Case 1: Scale sent direct body composition via Chipsea GATT
        if let fat = directFatPercent, fat > 1.0 {
            let lbm = round1(w * (1.0 - fat / 100.0))
            let musclePct = directMusclePercent.map { round1($0) }
            let muscleKg = musclePct.map { round1(w * $0 / 100.0) }
            let waterPct = directWaterPercent.map { round1($0) }
            let proteinPct: Double? = {
                if let mPct = musclePct, let wPct = waterPct {
                    return round1(max(5.0, min(30.0, mPct - wPct * 0.72)))
                }
                return nil
            }()
            return BodyComposition(
                bmi: bmi,
                bodyFatPercent: round1(fat),
                musclePercent: musclePct,
                muscleMassKg: muscleKg,
                waterPercent: waterPct,
                boneMassKg: directBoneKg.map { round1($0) },
                visceralFat: directVisceralFat.map { round1($0) },
                bmrKcal: calculatedBmr,
                proteinPercent: proteinPct,
                leanBodyMassKg: lbm,
                bodyAge: nil,
                bodyScore: estimateScore(bmi: bmi, bodyFat: fat, visceral: directVisceralFat ?? 0, isMale: isMale)
            )
        }

        // Case 2: Scale sent bioelectrical impedance (Ohms) -> compute OKOK V2 BIA formulas
        guard let z = impedanceOhm, z >= 50.0, z <= 3000.0, age >= 10 else {
            return BodyComposition(
                bmi: bmi,
                bodyFatPercent: nil,
                musclePercent: nil,
                muscleMassKg: nil,
                waterPercent: nil,
                boneMassKg: nil,
                visceralFat: nil,
                bmrKcal: calculatedBmr,
                proteinPercent: nil,
                leanBodyMassKg: nil,
                bodyAge: nil,
                bodyScore: nil
            )
        }

        let fatMassRaw = isMale
            ? (h * -0.3315) + (w * 0.6216) + (Double(age) * 0.0183) + (z * 0.0085) + 22.554
            : (h * -0.3332) + (w * 0.7509) + (Double(age) * 0.0196) + (z * 0.0072) + 22.7193

        let bodyFatPct = clamp((fatMassRaw / w) * 100.0, min: 5.0, max: 45.0)
        let fatMass = w * (bodyFatPct / 100.0)
        let lbm = max(10.0, w - fatMass)

        let muscleMass: Double = {
            if bodyFatPct > 45.0 { return (w * 0.95) - 4.0 }
            if bodyFatPct < 5.0 { return (w * 0.95) - 1.0 }
            let raw = isMale
                ? (h * 0.2867) + (w * 0.3894) - (Double(age) * 0.0408) - (z * 0.01235) - 15.7665
                : (h * 0.3186) + (w * 0.1934) - (Double(age) * 0.0206) - (z * 0.0132) - 16.4556
            return clamp(raw, min: 15.0, max: min(75.0, w * 0.88))
        }()

        let smm = clamp(
            (h * 0.2573) + (w * 0.1745) - (Double(age) * 0.0161) + (sexFactor * 2.4269) - (z * 0.017) - 20.2165,
            min: 15.0,
            max: 70.0
        )
        let musclePct = clamp((smm * 100.0) / w, min: 20.0, max: 75.0)

        let waterKg = isMale
            ? (h * 0.0939) + (w * 0.3758) - (Double(age) * 0.0032) - (z * 0.006925) + 0.097
            : (h * 0.0877) + (w * 0.2973) - (Double(age) * 0.0128) - (z * 0.00603) + 0.5175
        let waterPct = clamp((waterKg / w) * 100.0, min: 25.0, max: 80.0)
        let clampedWaterKg = w * (waterPct / 100.0)

        let boneKg = clamp(w - fatMass - muscleMass, min: 1.0, max: 4.5)

        let visceralRaw = isMale
            ? (h * -0.2675) + (w * 0.42) + (Double(age) * 0.1462) + (z * 0.0123) + 13.9871
            : (h * -0.1651) + (w * 0.2628) + (Double(age) * 0.0649) + (z * 0.0024) + 12.3445
        let visceral = clamp(visceralRaw, min: 1.0, max: 30.0)

        let proteinPct = clamp(((muscleMass - clampedWaterKg) / w) * 100.0, min: 8.0, max: 28.0)

        let bodyAgeRaw = isMale
            ? (h * -0.7471) + (w * 0.9161) + (Double(age) * 0.4184) + (z * 0.0517) + 54.2267
            : (h * -1.1165) + (w * 1.5784) + (Double(age) * 0.4615) + (z * 0.0415) + 83.2548
        let bodyAge = age >= 18 ? Int(clamp(bodyAgeRaw, min: 18.0, max: 80.0).rounded()) : nil

        let score = estimateScore(bmi: bmi, bodyFat: bodyFatPct, visceral: visceral, isMale: isMale)

        return BodyComposition(
            bmi: bmi,
            bodyFatPercent: round1(bodyFatPct),
            musclePercent: round1(musclePct),
            muscleMassKg: round1(muscleMass),
            waterPercent: round1(waterPct),
            boneMassKg: round1(boneKg),
            visceralFat: round1(visceral),
            bmrKcal: calculatedBmr,
            proteinPercent: round1(proteinPct),
            leanBodyMassKg: round1(lbm),
            bodyAge: bodyAge,
            bodyScore: score
        )
    }

    private static func estimateScore(bmi: Double, bodyFat: Double, visceral: Double, isMale: Bool) -> Int {
        let idealFat = isMale ? 16.5 : 24.0
        let idealBmi = 21.5
        let fatPenalty = abs(bodyFat - idealFat) * 1.25
        let bmiPenalty = abs(bmi - idealBmi) * 1.4
        let visceralPenalty = visceral > 9.0 ? (visceral - 9.0) * 1.8 : 0.0
        let raw = 98.0 - fatPenalty - bmiPenalty - visceralPenalty
        return Int(clamp(raw, min: 45.0, max: 99.0).rounded())
    }

    private static func clamp(_ val: Double, min minVal: Double, max maxVal: Double) -> Double {
        Swift.max(minVal, Swift.min(maxVal, val))
    }

    private static func round1(_ val: Double) -> Double {
        (val * 10.0).rounded() / 10.0
    }
}
