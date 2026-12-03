import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import build_items  # noqa: E402

CSV = """ID,Display_lang,InventoryType,OverallQualityID,ItemLevel,RequiredLevel,AllowableClass
18421,Backwood Helm,1,3,63,58,-1
2589,Linen Cloth,0,1,5,0,-1
13340,"Cape of the ""Black"" Baron",16,3,63,58,-1
99,Warrior Belt,6,2,50,45,1
100,,1,1,1,1,-1
"""


def test_keeps_gear_only_and_escapes(tmp_path):
    p = tmp_path / "ItemSparse.csv"
    p.write_text(CSV, encoding="utf-8")
    items = build_items.read_items(str(p))
    assert [i[0] for i in items] == [99, 13340, 18421]
    assert items[2] == (18421, "Backwood Helm", 1, 3, 63, 58, 0)
    assert items[0][6] == 1
    out = build_items.render(items, "1.60.1 (71139)")
    assert '[13340] = { "Cape of the \\"Black\\" Baron", 16, 3, 63, 58, 0 },' in out
    assert "3 items" in out
    assert out.strip().endswith("}")


def test_main_writes_file(tmp_path):
    p = tmp_path / "ItemSparse.csv"
    p.write_text(CSV, encoding="utf-8")
    out = tmp_path / "Items.lua"
    build_items.main([str(p), "--out", str(out), "--build", "test"])
    assert "QuartermasterItems = {" in out.read_text(encoding="utf-8")
