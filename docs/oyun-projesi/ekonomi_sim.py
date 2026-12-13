"""Kurmalı Atölye — 1. atölye için kaba ekonomi simülasyonu (yalnızca aktif oyun).

Model (tasarım varsayımı, gerçek oyuncu verisi DEĞİL):
- Tezgâhta 12 slot var. Aynı seviyedeki iki oyuncak makinesi birleşince bir üst seviye olur.
- L seviyeli makinenin geliri: B * G^(L-1) coin/sn
- Kutu (yeni makine) seviyesi: max(1, en yüksek seviye - GAP)
- Kutu fiyatı: C0 * CB^(kutu_seviyesi-1) * R^(o seviyeden alınan kutu sayısı)
- Oyuncu açgözlü oynar: parası yettikçe kutu alır, eşleşen her çifti birleştirir.
- "Reklamlı" senaryo: aktif oyun süresinin ortalamasında gelir çarpanı (x1.3 / x1.5).

Çalıştırma: python3 ekonomi_sim.py
"""

B, G = 1.0, 2.2          # L1 geliri ve seviye başına gelir çarpanı
SLOTS = 12
C0, CB, R, GAP = 15, 4.0, 1.12, 4
HOUR = 3600


def run(mult, seconds):
    coins, grid, t = 0.0, [1], 0
    bought, reached = {}, {}
    while t < seconds:
        coins += sum(B * G ** (k - 1) for k in grid) * mult
        t += 1
        box_lvl = max(1, max(grid) - GAP)
        while len(grid) < SLOTS:
            n = bought.get(box_lvl, 0)
            price = C0 * CB ** (box_lvl - 1) * R ** n
            if coins < price:
                break
            coins -= price
            bought[box_lvl] = n + 1
            grid.append(box_lvl)
        merged = True
        while merged:
            merged = False
            grid.sort()
            for i in range(len(grid) - 1):
                if grid[i] == grid[i + 1]:
                    lvl = grid[i]
                    del grid[i:i + 2]
                    grid.append(lvl + 1)
                    merged = True
                    break
        reached.setdefault(max(grid), t)
    return reached


if __name__ == "__main__":
    base = run(1.0, 10 * HOUR)
    print("Seviye | reklamsız (dk) | ort. x1.3 (dk) | ort. x1.5 (dk)")
    r13, r15 = run(1.3, 10 * HOUR), run(1.5, 10 * HOUR)
    for lvl in sorted(base):
        if lvl < 4:
            continue
        cells = [base.get(lvl), r13.get(lvl), r15.get(lvl)]
        print(lvl, *["-" if c is None else round(c / 60, 1) for c in cells], sep=" | ")
