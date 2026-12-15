"""Hand-kept tables for the 暗流 world (approximate; CI refreshes tariff and trade share from the World Bank)."""

# Natural Earth units left out of the playable set (no World Bank economy, disputed or tiny).
EXCLUDE = {"PRK", "TWN", "SOL", "PSX", "KOS", "PRI", "CYN", "SAH", "ATA", "ATF", "FLK", "GRL", "NCL", "SDS"}

# Small economies kept because they matter for trade.
EXTRA = {"SGP", "HKG", "ARE", "QAT", "KWT", "BHR", "OMN", "PAN", "CYP", "MLT", "ISL", "LUX", "EST", "LVA", "LTU",
         "SVN", "JAM", "BRN", "MAC", "DJI", "NAM", "BWA", "GAB", "ALB", "ARM", "MKD", "TTO", "MUS", "FJI"}

NAME_ZH = {
    "CHN": "中国", "KOR": "韩国", "HKG": "中国香港", "MAC": "中国澳门", "ARE": "阿联酋", "COD": "刚果（金）", "COG": "刚果（布）",
    "CAF": "中非", "BIH": "波黑", "DOM": "多米尼加", "RUS": "俄罗斯", "USA": "美国", "GBR": "英国", "LAO": "老挝",
    "CZE": "捷克", "SAU": "沙特阿拉伯", "TTO": "特立尼达和多巴哥", "MKD": "北马其顿", "MNG": "蒙古",
}

# Main container ports: (name, lat, lon). Others are picked automatically (largest coastal city).
PORT_OVERRIDE = {
    "CHN": ("上海", 31.23, 121.95), "USA": ("洛杉矶", 33.73, -118.26), "JPN": ("横滨", 35.44, 139.66),
    "DEU": ("汉堡", 53.54, 9.97), "IND": ("孟买", 18.95, 72.95), "GBR": ("费利克斯托", 51.95, 1.32),
    "FRA": ("勒阿弗尔", 49.48, 0.11), "ITA": ("热那亚", 44.40, 8.92), "BRA": ("桑托斯", -23.96, -46.30),
    "CAN": ("温哥华", 49.29, -123.11), "KOR": ("釜山", 35.10, 129.04), "RUS": ("圣彼得堡", 59.93, 30.20),
    "AUS": ("悉尼", -33.86, 151.21), "ESP": ("瓦伦西亚", 39.45, -0.32), "MEX": ("曼萨尼约", 19.05, -104.32),
    "IDN": ("雅加达", -6.10, 106.88), "NLD": ("鹿特丹", 51.95, 4.14), "SAU": ("吉达", 21.48, 39.17),
    "TUR": ("伊斯坦布尔", 40.98, 28.98), "CHE": None, "POL": ("格但斯克", 54.40, 18.67), "SWE": ("哥德堡", 57.70, 11.92),
    "BEL": ("安特卫普", 51.26, 4.40), "THA": ("林查班", 13.08, 100.88), "NGA": ("拉各斯", 6.44, 3.40),
    "ARG": ("布宜诺斯艾利斯", -34.60, -58.37), "EGY": ("塞得港", 31.26, 32.30), "ARE": ("杰贝阿里", 25.01, 55.06),
    "SGP": ("新加坡", 1.26, 103.84), "MYS": ("巴生港", 3.00, 101.39), "VNM": ("海防", 20.84, 106.70),
    "ZAF": ("德班", -29.87, 31.03), "PHL": ("马尼拉", 14.59, 120.96), "PAK": ("卡拉奇", 24.84, 66.98),
    "CHL": ("圣安东尼奥", -33.59, -71.62), "COL": ("卡塔赫纳", 10.40, -75.53), "BGD": ("吉大港", 22.31, 91.80),
    "HKG": ("香港", 22.30, 114.17), "PAN": ("科隆", 9.36, -79.90), "IRN": ("阿巴斯港", 27.15, 56.21),
    "PER": ("卡亚俄", -12.05, -77.15), "NOR": ("奥斯陆", 59.90, 10.73), "DNK": ("奥胡斯", 56.15, 10.22),
    "ISR": ("海法", 32.82, 35.00), "GRC": ("比雷埃夫斯", 37.94, 23.62), "PRT": ("锡尼什", 37.95, -8.87),
    "MAR": ("丹吉尔地中海港", 35.89, -5.50), "OMN": ("塞拉莱", 16.94, 54.00), "QAT": ("哈马德港", 25.02, 51.62),
    "LKA": ("科伦坡", 6.95, 79.84), "KEN": ("蒙巴萨", -4.06, 39.67), "TZA": ("达累斯萨拉姆", -6.82, 39.30),
    "UKR": ("敖德萨", 46.49, 30.74), "ROU": ("康斯坦察", 44.17, 28.65), "NZL": ("奥克兰", -36.84, 174.78),
    "IRL": ("都柏林", 53.35, -6.20), "FIN": ("赫尔辛基", 60.15, 24.95), "DJI": ("吉布提", 11.60, 43.13),
    "KWT": ("舒韦赫", 29.35, 47.93), "IRQ": ("乌姆盖斯尔", 30.03, 47.95), "VEN": ("卡贝略港", 10.48, -68.01),
    "ECU": ("瓜亚基尔", -2.27, -79.90), "MMR": ("仰光", 16.77, 96.17), "KHM": ("西哈努克港", 10.63, 103.50),
    "GHA": ("特马", 5.63, 0.01), "CIV": ("阿比让", 5.30, -4.01), "SEN": ("达喀尔", 14.68, -17.43),
    "AGO": ("罗安达", -8.80, 13.23), "MOZ": ("马普托", -25.97, 32.57), "DZA": ("阿尔及尔", 36.77, 3.06),
    "TUN": ("拉迪斯", 36.80, 10.30), "LBY": ("的黎波里", 32.90, 13.18), "YEM": ("亚丁", 12.79, 44.98),
    "JOR": ("亚喀巴", 29.52, 35.00), "SDN": ("苏丹港", 19.61, 37.22), "CUB": ("哈瓦那", 23.14, -82.36),
    "DOM": ("圣多明各", 18.47, -69.89), "URY": ("蒙得维的亚", -34.90, -56.21), "CRI": ("利蒙港", 9.99, -83.02),
    "GTM": ("圣托马斯", 15.70, -88.62), "HND": ("科尔特斯港", 15.84, -87.94), "BRN": ("摩拉港", 5.02, 115.07),
    "MAC": ("澳门", 22.19, 113.55), "CMR": ("杜阿拉", 4.05, 9.69), "MDG": ("图阿马西纳", -18.15, 49.42),
    "LBN": ("贝鲁特", 33.90, 35.52), "SYR": ("拉塔基亚", 35.52, 35.77), "GEO": ("波季", 42.15, 41.67),
    "AZE": None, "KAZ": None, "TKM": None, "UZB": None,
}

NO_PORT = {k for k, v in PORT_OVERRIDE.items() if v is None} | {
    "AFG", "AUT", "BLR", "BOL", "BWA", "BFA", "BDI", "CAF", "TCD", "CZE", "ETH", "HUN", "KGZ", "LAO", "LSO", "MWI",
    "MLI", "MDA", "MNG", "NPL", "NER", "PRY", "RWA", "SRB", "SVK", "SSD", "TJK", "UGA", "ZMB", "ZWE", "MKD", "ARM", "LUX",
}
PORT_OVERRIDE = {k: v for k, v in PORT_OVERRIDE.items() if v is not None}

# Weighted mean applied tariff, all products, % (approximate).
TARIFF = {
    "USA": 3.0, "CHN": 2.9, "JPN": 1.9, "DEU": 1.4, "GBR": 1.6, "FRA": 1.4, "ITA": 1.4, "ESP": 1.4, "NLD": 1.4,
    "BEL": 1.4, "POL": 1.4, "SWE": 1.4, "AUT": 1.4, "IRL": 1.4, "DNK": 1.4, "FIN": 1.4, "PRT": 1.4, "GRC": 1.4,
    "CZE": 1.4, "ROU": 1.4, "HUN": 1.4, "SVK": 1.4, "BGR": 1.4, "HRV": 1.4, "SVN": 1.4, "LTU": 1.4, "LVA": 1.4,
    "EST": 1.4, "LUX": 1.4, "CYP": 1.4, "MLT": 1.4, "CHE": 1.6, "NOR": 1.2, "ISL": 1.0, "KOR": 5.0, "IND": 6.6,
    "BRA": 7.6, "RUS": 4.1, "MEX": 1.6, "CAN": 1.5, "AUS": 1.0, "IDN": 2.0, "TUR": 3.6, "SAU": 4.8, "ARE": 4.0,
    "SGP": 0.0, "HKG": 0.0, "MAC": 0.0, "MYS": 3.6, "THA": 3.4, "VNM": 1.3, "PHL": 2.2, "ZAF": 4.6, "NGA": 10.6,
    "EGY": 9.8, "ARG": 7.1, "CHL": 0.6, "COL": 4.7, "PER": 0.9, "PAK": 8.4, "BGD": 12.2, "ISR": 1.6, "NZL": 1.3,
    "IRN": 14.5, "QAT": 3.8, "KWT": 4.0, "OMN": 3.9, "BHR": 4.4, "PAN": 6.4, "KEN": 9.5, "ETH": 10.6, "UKR": 2.3,
    "KAZ": 3.0, "VEN": 11.9, "DZA": 9.8, "MAR": 7.2, "LKA": 6.5, "MMR": 4.7, "KHM": 5.5, "GHA": 9.2, "CIV": 8.2,
    "ECU": 5.2, "URY": 5.8, "CRI": 3.6, "DOM": 5.5, "TUN": 9.1, "JOR": 4.3, "IRQ": 8.0, "AGO": 8.4, "TZA": 9.7,
}

# Trade (exports + imports) as % of GDP (approximate).
TRADE = {
    "USA": 25, "CHN": 37, "JPN": 45, "DEU": 88, "GBR": 64, "FRA": 70, "ITA": 66, "IND": 46, "BRA": 34, "CAN": 67,
    "RUS": 46, "KOR": 89, "AUS": 50, "ESP": 72, "MEX": 80, "IDN": 41, "NLD": 165, "SAU": 63, "TUR": 72, "CHE": 140,
    "POL": 112, "SWE": 99, "BEL": 165, "ARG": 31, "THA": 129, "NGA": 33, "EGY": 41, "ARE": 175, "SGP": 330, "HKG": 370,
    "MYS": 131, "VNM": 184, "ZAF": 65, "PHL": 69, "PAK": 31, "CHL": 66, "COL": 41, "BGD": 33, "IRL": 220, "ISR": 57,
    "DNK": 120, "NOR": 76, "AUT": 115, "FIN": 86, "PRT": 93, "GRC": 86, "CZE": 145, "HUN": 160, "SVK": 190, "ROU": 85,
    "NZL": 56, "IRN": 47, "QAT": 98, "KWT": 100, "PAN": 84, "LUX": 380, "MLT": 290, "CYP": 150, "EST": 160, "LTU": 160,
    "SVN": 165, "BHR": 160, "OMN": 100, "KHM": 135, "ETH": 22, "KAZ": 64, "UKR": 75, "MMR": 50, "LKA": 50,
}

# Customs strength 0..1 (game value: base chance that a smuggled load is checked).
CUSTOMS = {
    "USA": 0.78, "CHN": 0.72, "JPN": 0.72, "DEU": 0.66, "GBR": 0.66, "FRA": 0.64, "AUS": 0.76, "CAN": 0.66,
    "KOR": 0.68, "SGP": 0.74, "HKG": 0.55, "ARE": 0.42, "NLD": 0.60, "BEL": 0.58, "RUS": 0.55, "IND": 0.52,
    "BRA": 0.48, "MEX": 0.40, "TUR": 0.50, "SAU": 0.58, "PAN": 0.30, "IRN": 0.52, "ISR": 0.75, "CHE": 0.68,
    "NZL": 0.74, "NOR": 0.65, "MYS": 0.42, "THA": 0.42, "VNM": 0.40, "PHL": 0.32, "IDN": 0.36, "NGA": 0.30,
    "MAC": 0.40, "QAT": 0.55, "OMN": 0.45, "DJI": 0.28, "GRC": 0.45, "MLT": 0.40, "CYP": 0.45,
}

# Protection of local industry 0..1 (how fast alertness grows when your goods crowd out local firms).
PROTECT = {
    "USA": 0.75, "CHN": 0.75, "IND": 0.80, "BRA": 0.70, "RUS": 0.70, "JPN": 0.60, "KOR": 0.62, "DEU": 0.55,
    "FRA": 0.62, "TUR": 0.65, "IDN": 0.65, "ARG": 0.75, "SGP": 0.20, "HKG": 0.15, "ARE": 0.25, "PAN": 0.25,
    "NLD": 0.35, "CHE": 0.45, "MAC": 0.20, "QAT": 0.30, "IRN": 0.75, "EGY": 0.65, "NGA": 0.70, "ZAF": 0.60,
}

# Air hubs (0..3): bring small random spread to faraway countries.
AIR_HUB = {
    "ARE": 3, "SGP": 3, "HKG": 3, "QAT": 3, "USA": 3, "GBR": 3, "DEU": 2, "NLD": 2, "FRA": 2, "TUR": 3, "CHN": 2,
    "JPN": 2, "KOR": 2, "THA": 1, "MYS": 1, "IND": 1, "ESP": 1, "ITA": 1, "CAN": 1, "AUS": 1, "BRA": 1, "MEX": 1,
    "SAU": 1, "ETH": 2, "PAN": 2, "CHE": 1, "IRL": 1, "EGY": 1, "ZAF": 1, "KEN": 1, "RUS": 1,
}
