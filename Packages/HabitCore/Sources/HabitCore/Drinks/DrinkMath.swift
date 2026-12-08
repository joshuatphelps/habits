public enum DrinkMath {
    /// The part of a drink that counts toward the water goal, e.g. 12 oz of
    /// coffee at 90% hydration counts as 10.8 oz.
    public static func hydratingAmount(amount: Double, hydrationPercent: Double) -> Double {
        max(amount, 0) * min(max(hydrationPercent, 0), 100) / 100
    }

    /// Caffeine in `amount` of a drink whose serving is `servingAmount` with `caffeinePerServing` mg.
    public static func caffeine(
        amount: Double, servingAmount: Double, caffeinePerServing: Double
    ) -> Double {
        guard servingAmount > 0 else { return 0 }
        return max(amount, 0) / servingAmount * max(caffeinePerServing, 0)
    }
}
