"""Scenario calculator, EUR/year; no network, no billing changes."""
import argparse, csv, json, math, sys
from pathlib import Path

def model(cfg):
    rate = cfg["vat"]
    fee = cfg["store_fee"]
    rc = cfg["revenuecat_reserve"]
    price = cfg["annual_price_ttc"]
    if not (price > 0 and rate >= 0 and 0 <= fee < 1 and 0 <= rc < 1):
        raise ValueError("Invalid price or rate")
    net = price / (1 + rate) * (1 - fee) - price * rc
    if net <= 0 or len(cfg["users"]) != len(cfg["fixed_annual_eur"]):
        raise ValueError("Invalid net price or cohort list")
    out = []
    for name, s in cfg["scenarios"].items():
        if any(not isinstance(v,(int,float)) or not math.isfinite(v) or v<0 for v in s.values()):
            raise ValueError("Invalid cost")
        free = s["document"] + s["bilan"] + s["other_free"] + s["storage_free"]
        paid = 20*s["document"] + 5*s["bilan"] + s["other_paid"] + s["storage_paid"]
        margin = net - paid + free
        for users, fixed in zip(cfg["users"], cfg["fixed_annual_eur"]):
            if users <= 0 or fixed < 0: raise ValueError("Invalid cohort")
            break_even = (free + fixed/users)/margin if margin>0 else None
            for conversion in cfg["conversion"]:
                if not 0<=conversion<=1: raise ValueError("Invalid conversion")
                subscribers = users*conversion
                revenue = subscribers*net
                variable = (users-subscribers)*free+subscribers*paid
                out.append(dict(scenario=name, users=users, conversion=conversion, subscribers=subscribers,
                                net_revenue=round(revenue,2), variable_cost=round(variable,2),
                                fixed_cost=fixed, contribution=round(revenue-variable-fixed,2),
                                break_even_conversion=None if break_even is None else round(break_even,5)))
    return out

if __name__ == "__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--config", type=Path, default=Path(__file__).resolve().parents[1]/"docs/production/financial_assumptions.json")
    args=p.parse_args()
    rows=model(json.loads(args.config.read_text()))
    writer=csv.DictWriter(sys.stdout,fieldnames=list(rows[0]))
    writer.writeheader()
    writer.writerows(rows)
