Bus = {}

-- Job and skill names. The skill must exist in kora_skills (`Config.skillOrder`).
Bus.Job = 'bus'
Bus.Skill = 'busdriving'

-- Driving rules checked by the server at every stop.
Bus.StopRadius = 10.0 -- metres between the bus and the stop point
Bus.StopMaxSpeed = 1.5 -- metres per second; the bus has to be (nearly) stopped
Bus.MaxAverageSpeed = 45.0 -- metres per second; faster stop-to-stop times are refused
Bus.MinDwellSeconds = 3 -- minimum time the doors stay open at a stop
Bus.SecondsPerPassenger = 1.5 -- extra dwell time per boarding or alighting passenger
Bus.ReturnDistance = 25.0 -- metres from Depot.coords within which the bus can be returned
Bus.StartDistance = 5.0 -- metres from a depot ped within which a route can be started

-- Pay and XP scale with the driver's bus driving level:
-- multiplier = 1 + min((level - 1) * LevelPayBonus, MaxLevelPayBonus)
Bus.LevelPayBonus = 0.01
Bus.MaxLevelPayBonus = 0.5

-- Cosmetic passenger peds (client only, never networked).
Bus.PassengerModels = {
    'a_f_m_bevhills_01',
    'a_f_m_business_02',
    'a_f_m_tourist_01',
    'a_f_y_business_01',
    'a_f_y_hipster_01',
    'a_f_y_tourist_01',
    'a_m_m_business_01',
    'a_m_m_eastsa_01',
    'a_m_m_genfat_01',
    'a_m_m_tourist_01',
    'a_m_y_business_01',
    'a_m_y_hipster_01',
    'a_m_y_latino_01',
    'a_m_y_stbla_01',
    'a_m_y_vinewood_01',
}

Bus.Depot = {
    coords = vector3(445.59, -588.06, 28.51),
    peds = {
        { model = 's_m_m_gentransport', coords = vector4(445.56, -594.92, 28.5, 350.88) },
    },
    spawns = {
        vector4(445.59, -588.06, 28.51, 269.4),
        vector4(473.52, -589.67, 28.5, 172.63),
        vector4(462.22, -641.15, 28.45, 175.0),
    },
    blip = { label = 'Bus Depot', sprite = 513, color = 38, scale = 0.8, display = 4 },
}

Bus.StopBlip = { sprite = 513, color = 5, scale = 0.8 }

-- Routes are offered at the depot ped. `level` is the minimum bus driving level.
-- Pay: payPerStop + payPerPassenger for each boarding passenger, paid at every stop,
-- then completionBonus on returning the bus. All amounts use the level multiplier.
-- XP: xpPerStop + xpPerPassenger per boarding passenger, then completionXp.
Bus.Routes = {
    {
        id = 'downtown',
        label = 'Downtown Loop',
        level = 1,
        vehicle = 'bus',
        capacity = 15,
        maxBoarding = 4,
        payPerStop = 30,
        payPerPassenger = 4,
        completionBonus = 100,
        xpPerStop = 15,
        xpPerPassenger = 2,
        completionXp = 40,
        stops = {
            vector4(303.92, -766.28, 29.31, 256.12),
            vector4(114.26, -781.23, 31.41, 157.4),
            vector4(-176.25, -819.69, 31.09, 249.15),
            vector4(-504.54, -670.74, 33.09, 359.55),
            vector4(-691.55, -670.43, 30.88, 0.05),
            vector4(-249.28, -886.85, 30.6, 340.17),
            vector4(356.8, -1067.24, 29.56, 358.5),
        },
    },
    {
        id = 'westside',
        label = 'Rockford & Del Perro',
        level = 5,
        vehicle = 'bus',
        capacity = 15,
        maxBoarding = 5,
        payPerStop = 40,
        payPerPassenger = 5,
        completionBonus = 150,
        xpPerStop = 20,
        xpPerPassenger = 3,
        completionXp = 60,
        stops = {
            vector4(114.26, -781.23, 31.41, 157.4),
            vector4(-505.95, 23.29, 44.78, 185.54),
            vector4(-694.55, -4.33, 38.26, 198.11),
            vector4(-931.47, -123.26, 37.76, 208.75),
            vector4(-1528.4, -464.87, 35.41, 216.19),
            vector4(-1474.82, -633.75, 30.64, 33.81),
            vector4(-681.81, -378.59, 34.27, 338.15),
        },
    },
    {
        id = 'airport',
        label = 'Airport Express',
        level = 10,
        vehicle = 'airbus',
        capacity = 15,
        maxBoarding = 6,
        payPerStop = 55,
        payPerPassenger = 6,
        completionBonus = 200,
        xpPerStop = 30,
        xpPerPassenger = 3,
        completionXp = 90,
        stops = {
            vector4(-110.73, -1686.69, 29.31, 232.34),
            vector4(-138.05, -1992.4, 22.81, 357.71),
            vector4(-1026.65, -2736.74, 20.17, 331.14),
            vector4(-1169.42, -1474.56, 4.38, 303.66),
            vector4(-557.27, -848.82, 27.67, 7.73),
        },
    },
    {
        id = 'blaine',
        label = 'Blaine County Coach',
        level = 20,
        vehicle = 'coach',
        capacity = 9,
        maxBoarding = 5,
        payPerStop = 90,
        payPerPassenger = 10,
        completionBonus = 400,
        xpPerStop = 60,
        xpPerPassenger = 5,
        completionXp = 200,
        stops = {
            vector4(788.07, -775.43, 26.42, 89.13),
            vector4(956.88, 124.86, 80.99, 50.44),
            vector4(1279.02, 2693.0, 37.61, 180.19),
            vector4(1904.35, 3745.13, 32.37, 30.63),
            vector4(1681.28, 4828.05, 42.05, 93.05),
            vector4(1634.95, 6425.32, 27.92, 166.19),
            vector4(-216.92, 6175.77, 31.2, 226.68),
        },
    },
    {
        id = 'coastal',
        label = 'Great Ocean Coach',
        level = 35,
        vehicle = 'coach',
        capacity = 9,
        maxBoarding = 5,
        payPerStop = 110,
        payPerPassenger = 12,
        completionBonus = 600,
        xpPerStop = 80,
        xpPerPassenger = 6,
        completionXp = 300,
        stops = {
            vector4(-1730.9, -707.79, 10.09, 323.87),
            vector4(-3125.69, 1125.79, 20.61, 264.6),
            vector4(-2241.53, 4311.27, 47.96, 240.63),
            vector4(-1533.09, 4994.2, 62.15, 228.94),
            vector4(-216.92, 6175.77, 31.2, 226.68),
            vector4(1634.95, 6425.32, 27.92, 166.19),
        },
    },
}

Globals.Bus = Bus
