extension Drill {
    /// The built-in drills. Pars and ratings are published goals where one exists;
    /// `scoringNotes` says so when a number is only a suggestion.
    public static let library: [Drill] = [billDrill, elPresidente, failureDrill, fast, boxDrill]

    public static let billDrill: Drill = {
        var d = Drill(id: "bill", name: "Bill Drill",
                      summary: "Six rounds, one target, as fast as you can keep them in the A-zone.",
                      distance: "7 yards", target: "One USPSA/IPSC silhouette", rounds: 6,
                      startPosition: "Holstered, facing the target, hands relaxed or in surrender position",
                      steps: ["On the beep, draw and get a full firing grip.",
                              "Fire six rounds at the center A-zone.",
                              "Track the sights through every shot. Pull the trigger again only when they are back in the A-zone."],
                      parTime: 3.0)
        d.background = "Usually credited to competitor and pistolsmith Bill Wilson."
        d.skills = ["Draw", "Recoil control", "Trigger speed"]
        d.setup = ["Place one silhouette at 7 yards.", "Load at least six rounds."]
        d.scoringNotes = "Only A-zone hits count, and all six must be there. Published pars vary: 3.5 s is a reasonable goal, 3.0 s a common standard, and 2.0 s expert level."
        d.tiers = [Tier(name: "Expert", under: 2.0), Tier(name: "Standard", under: 3.0), Tier(name: "Solid", under: 3.5)]
        return d
    }()

    public static let elPresidente: Drill = {
        var d = Drill(id: "elpresidente", name: "El Presidente",
                      summary: "Turn, draw, two rounds on each of three targets, reload, and do it again.",
                      distance: "10 yards", target: "Three USPSA/IPSC silhouettes, 1 yard apart", rounds: 12,
                      startPosition: "Facing away from the targets, hands in surrender position, pistol holstered",
                      steps: ["On the beep, turn to face the targets. Draw only after you have turned downrange.",
                              "Fire two rounds at each of the three targets.",
                              "Reload.",
                              "Fire two more rounds at each target."],
                      parTime: 10.0)
        d.background = "Developed by Jeff Cooper in the 1970s."
        d.skills = ["Turn and draw", "Target transitions", "Reload"]
        d.setup = ["Place three silhouettes in a line at 10 yards, about 1 yard apart.",
                   "Load six rounds in the pistol and six in a spare magazine.",
                   "Check that your range allows drawing and turning starts. If not, start facing the targets."]
        d.scoringNotes = "The classic par is 10 seconds (12 for a revolver). Scored here by hit factor with USPSA minor points: A 5, C 3, D 1, miss −10, divided by your time."
        d.scoring = .hitFactor
        return d
    }()

    public static let failureDrill: Drill = {
        var d = Drill(id: "failure", name: "Failure Drill (Mozambique)",
                      summary: "Two to the body, then one precise shot to the head.",
                      distance: "7 yards", target: "One silhouette with a marked head box", rounds: 3,
                      startPosition: "Holstered, facing the target",
                      steps: ["On the beep, draw and fire two quick rounds to the upper chest.",
                              "Move the sights to the head box and slow down enough to confirm them.",
                              "Fire one aimed round to the head box."],
                      parTime: 3.0)
        d.background = "Also called Failure to Stop."
        d.skills = ["Draw", "Changing pace", "Precision under time"]
        d.setup = ["Place one silhouette at 7 yards.", "Load at least three rounds."]
        d.scoringNotes = "A missed head shot fails the run whatever the time. There is no official par: 3.0 s is a solid goal, and under 2.5 s is above average."
        d.tiers = [Tier(name: "Expert", under: 1.5), Tier(name: "Above average", under: 2.5), Tier(name: "Solid", under: 3.0)]
        return d
    }()

    public static let fast: Drill = {
        var d = Drill(id: "fast", name: "F.A.S.T.",
                      summary: "Two to a 3×5 card, slide-lock reload, four to an 8-inch circle.",
                      distance: "7 yards", target: "3×5 in card (head) above an 8 in circle (body)", rounds: 6,
                      startPosition: "Holstered, from concealment or a retention holster, hands relaxed",
                      steps: ["On the beep, draw and fire two rounds at the 3×5 card.",
                              "Reload from slide lock.",
                              "Fire four rounds at the 8-inch circle."],
                      parTime: 7.0)
        d.background = "The Fundamentals, Accuracy & Speed Test, designed by Todd Louis Green of pistol-training.com."
        d.skills = ["Draw", "Precision", "Slide-lock reload", "Recoil control"]
        d.setup = ["Place the card and circle on one target at 7 yards.",
                   "Load exactly two rounds in the pistol, so it locks open after the second shot.",
                   "Load at least four rounds in a spare magazine."]
        d.scoringNotes = "Each miss on the card adds 2 seconds and each miss on the circle adds 1. The official rules also adjust for some holster types, which this app doesn't."
        d.scoring = .timePlus([Penalty(name: "Card misses", seconds: 2), Penalty(name: "Circle misses", seconds: 1)])
        d.tiers = [Tier(name: "Expert", under: 5), Tier(name: "Advanced", under: 7),
                   Tier(name: "Intermediate", under: 10), Tier(name: "Novice", under: .greatestFiniteMagnitude)]
        return d
    }()

    public static let boxDrill: Drill = {
        var d = Drill(id: "box", name: "Box Drill",
                      summary: "Two to each body, then one to each head, across two targets.",
                      distance: "7 yards", target: "Two silhouettes with marked head boxes, 2–3 yards apart", rounds: 6,
                      startPosition: "Holstered, facing between the targets",
                      steps: ["On the beep, draw and fire two rounds to the chest of the first target.",
                              "Move to the second target and fire two rounds to the chest.",
                              "Move up and fire one round to the second target's head box.",
                              "Move back and fire one round to the first target's head box."],
                      parTime: 5.0)
        d.background = "A two-target extension of the Failure Drill. The sights trace a box."
        d.skills = ["Target transitions", "Changing pace", "Precision"]
        d.setup = ["Place two silhouettes at 7 yards, 2 to 3 yards apart.", "Load at least six rounds."]
        d.scoringNotes = "Every hit must be in its zone. There is no official par, and a clean run under 5 seconds is a suggested goal."
        d.tiers = [Tier(name: "Goal met", under: 5)]
        return d
    }()
}
