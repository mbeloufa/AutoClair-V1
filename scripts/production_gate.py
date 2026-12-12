"""Manual evidence gate. Reporting is not authorization to release."""
import argparse,json,sys
from pathlib import Path
REQUIRED={"android_16k","physical_qa","promo","unit_economics","prod_backend","billing","legal","android_store","ios_store"}
def blockers(state):
    gates=state.get("gates",{})
    return [k for k in sorted(REQUIRED) if not isinstance(gates.get(k),dict) or gates[k].get("approved") is not True or not str(gates[k].get("evidence","")).strip()]
if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--report",action="store_true",help="Report only, no release authorization")
    p.add_argument("--state",type=Path,default=Path(__file__).resolve().parents[1]/"docs/production/launch_state.json")
    a=p.parse_args();state=json.loads(a.state.read_text());issues=blockers(state)
    print(json.dumps({"decision":"NO_GO" if issues else "EVIDENCE_REVIEW_REQUIRED","blockers":issues},indent=2))
    # Even completed evidence requires explicit release approval in deployment tooling.
    sys.exit(0 if a.report else 1)
