from __future__ import annotations

import argparse
import json
import re
import sys
import time
from pathlib import Path
from datetime import datetime
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

try:
    import oci
except ImportError:
    print("The oci module is required. Please install it with 'pip install oci'.")
    sys.exit(1)

def retryable_oci_error(exc: BaseException) -> bool:
    status = getattr(exc, "status", None)
    if status == 429 or (isinstance(status, int) and 500 <= status < 600):
        return True

    if isinstance(exc, oci.exceptions.RequestException):
        return True

    return isinstance(exc, (ConnectionError, TimeoutError, BrokenPipeError))


try:
    from tenacity import retry, retry_if_exception, stop_after_attempt, wait_exponential
    oci_retry = retry(
        retry=retry_if_exception(retryable_oci_error),
        stop=stop_after_attempt(5),
        wait=wait_exponential(multiplier=1, min=2, max=30),
        reraise=True,
    )

except ImportError:
    print("The tenacity module is required. Please install it with 'pip install tenacity'.")
    oci_retry = ()


SANITY: int = 0
SANITY_BREAKPOINT: int = 20
SANITY_SLEEP_SECS: int = 30
SANITY_SLEEP_INCREMENT: int = 10

DURATION_MULTIPLIER: list[int] = [int(i/10)+1 for i in range(SANITY_BREAKPOINT)]  
SLEEP_DURATIONS: list[int] = [SANITY_SLEEP_SECS + (SANITY_SLEEP_INCREMENT*DURATION_MULTIPLIER[i]) * i for i in range(SANITY_BREAKPOINT)]
MAX_SLEEP_DURATION: int    = max(*SLEEP_DURATIONS)
MAX_SLEEP_DURATION_LEN:int = len(str(MAX_SLEEP_DURATION))

# print (f"{DURATION_MULTIPLIER=}")
# print (f"{SLEEP_DURATIONS=}")
# print (f"{MAX_SLEEP_DURATION=}")
# print (f"{MAX_SLEEP_DURATION_LEN=}")
# exit()

CHUNK_SIZE:int  = 1048576
ANSI_ESCAPE_RE = re.compile(
    r"(?:"
    r"\x1B\][^\x07]*(?:\x07|\x1B\\)|"
    r"\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~])|"
    r"\[[0-?]*[ -/]*[@-~]"
    r")"
)


def strip_escape_sequences(text: str) -> str:
    return ANSI_ESCAPE_RE.sub("", text)


def load_state(state_file: Path) -> dict:
    assert state_file.is_file(), f"State file not found: {state_file}"
    return json.loads(state_file.read_text(encoding="utf-8"))


def find_resource(state: dict, resource_type: str, resource_name: str = "") -> dict:
    resources = state.get("resources", [])

    for resource in resources:
        if resource.get("type") != resource_type:
            continue
        if resource_name and resource.get("name") != resource_name:
            continue
        instances = resource.get("instances", [])
        if instances:
            return instances[0].get("attributes", {})

    raise KeyError(f"Terraform resource not found: {resource_type}.{resource_name}")


def load_terraform_auth(tfvars_file: Path) -> dict:
    text = tfvars_file.read_text(encoding="utf-8")
    match = re.search(r"(?ms)^oci\s*=\s*\{(.*?)^\}", text)
    if not match:
        raise KeyError("Could not find the oci block in terraform.tfvars")

    block = match.group(1)
    values = {}
    for key in ("tenancy_ocid", "region", "user_ocid", "fingerprint", "private_key_path"):
        found = re.search(rf'(?m)^\s*{key}\s*=\s*"([^"]*)"', block)
        if found:
            values[key] = found.group(1)

    required = ("tenancy", "region", "user", "fingerprint", "key_file")
    config = {
        "tenancy": values.get("tenancy_ocid", ""),
        "region": values.get("region", ""),
        "user": values.get("user_ocid", ""),
        "fingerprint": values.get("fingerprint", ""),
        "key_file": str(Path(values["private_key_path"]).expanduser()),
        "pass_phrase": None,
    }

    missing = [name for name in required if not config[name] and name != "pass_phrase"]
    if missing:
        raise KeyError(f"Missing OCI authentication values in terraform.tfvars: {missing}")

    return config


def load_config(profile: str, tfvars_file: Path) -> dict:
    if profile:
        return oci.config.from_file(profile_name=profile)

    try:
        return oci.config.from_file()
    except oci.exceptions.ConfigFileNotFound:
        return load_terraform_auth(tfvars_file)


@oci_retry
def delete_matching_console_histories(
    compute: oci.core.ComputeClient,
    compartment_id: str,
    instance_id: str,
    display_name: str,
) -> int:
    deleted = 0

    response = compute.list_console_histories(
        compartment_id,
        instance_id=instance_id,
    )

    for history in response.data:
        if history.display_name != display_name:
            continue

        # print(f"Deleting existing console history: {history.id}")
        compute.delete_console_history(history.id)
        deleted += 1

    return deleted


@oci_retry
def capture_history(compute: oci.core.ComputeClient, instance_id: str, display_name: str):
    details = oci.core.models.CaptureConsoleHistoryDetails(
        instance_id=instance_id,
        display_name=display_name,
    )
    response = compute.capture_console_history(details)
    return response.data


@oci_retry
def wait_for_capture(compute: oci.core.ComputeClient, history_id: str, timeout: int) -> None:
    deadline = time.monotonic() + timeout

    while time.monotonic() < deadline:
        response = compute.get_console_history(history_id)
        state = response.data.lifecycle_state
        if state == "SUCCEEDED":
            return
        if state in {"FAILED", "CANCELED"}:
            raise RuntimeError(f"Console history capture failed with state: {state}")
        time.sleep(2)

    raise TimeoutError(f"Console history capture did not finish within {timeout} seconds")


def text_value(value) -> str:
    if isinstance(value, bytes):
        return value.decode("utf-8", errors="replace")
    if value is None:
        return ""
    return str(value)


@oci_retry
def download_history(compute: oci.core.ComputeClient, history_id: str) -> tuple[str, int]:
    chunks: list[str] = []
    offset = 0
    index = 0
    remaining = -1

    while True:
        index += 1
        # print(f"{index:03} : offset={offset:>10,} remaining={remaining:>10,}")
        response = compute.get_console_history_content(
            history_id,
            offset=offset,
            length=CHUNK_SIZE,
        )

        data = text_value(response.data)
        if not data:
            break

        chunks.append(data)
        offset += len(data.encode("utf-8"))

        remaining = int(response.headers.get("opc-bytes-remaining", "0") or 0)
        if remaining <= 0:
            break

    full_text = "".join(chunks)
    return full_text, len(full_text.encode("utf-8"))


def main() -> int:
    parser = argparse.ArgumentParser(description="Capture OCI console history and write it to a log file")
    parser.add_argument("--workspace", default="", help="Terraform Workspace",type=str)
    parser.add_argument("--state", default="terraform.tfstate", help="Terraform state file",type=str)
    parser.add_argument("--tfvars", default="terraform.tfvars", help="Terraform OCI authentication values",type=str)
    parser.add_argument("--profile", default="", help="OCI config profile name",type=str)
    parser.add_argument("--output", default="", help="Output log file",type=str)
    parser.add_argument("--history-id", default="", help="Use an existing console history OCID instead of creating one",type=str)
    parser.add_argument("--timeout", default=300, help="Capture wait timeout in seconds",type=int)
    parser.add_argument("--wait", action="store_true", help="keep retrying until cloud-init is complete")
    args = parser.parse_args()

    thisDir=Path(__file__).parent
    if args.workspace:
        baseDir=thisDir.joinpath(*['terraform.tfstate.d', args.workspace])
    else:
        baseDir=thisDir
    

    state_file = baseDir.joinpath(args.state).resolve()
    state = load_state(state_file)

    instance_id = ""
    history_id = args.history_id

    if not history_id:
        instance = find_resource(state, "oci_core_instance", "compute_instance")
        instance_id = instance["id"]

    if not args.output:
        vm_resource = find_resource(state, "oci_core_instance", "compute_instance")
        vm_name = vm_resource.get("display_name") or "vm"
        output_file = thisDir.joinpath("output", vm_name, "console.log")
    else:
        output_file = thisDir.joinpath(args.output)

    output_file = output_file.resolve()
    output_file.parent.mkdir(parents=True, exist_ok=True)


    tfvars_file = thisDir.joinpath(args.tfvars).resolve()
    config = load_config(args.profile, tfvars_file)
    oci.config.validate_config(config)


    vm_output = state.get("outputs", {}).get("vm", {}).get("value", {})
    vm_timezone = str(vm_output.get("timezone") or "UTC")

    while True:
        fallbackTZ = "UTC"
        try:
            vm_tz = ZoneInfo(vm_timezone)
            break
        except ZoneInfoNotFoundError:
            if vm_timezone == fallbackTZ:
                raise SystemExit(f"Timezone '{vm_timezone}' not found and fallback to UTC failed.")
            print(f"Timezone '{vm_timezone}' not found. Falling back to UTC.", file=sys.stderr)
            vm_timezone = fallbackTZ
            continue

    now = datetime.now(tz=vm_tz).isoformat()

    compute = oci.core.ComputeClient(config)

    vm_resource = find_resource(state, "oci_core_instance", "compute_instance")
    vm_name = vm_resource.get("display_name") or "console-history"
    display_name = f"{vm_name}-console"
    # print(f"Creating console history for instance: {vm_name}")
    compartment_id = vm_resource.get("compartment_id") or config["tenancy"]
    instance_id = vm_resource.get("id")

    def doTheHistory(history_id=None):
        if not history_id:
            #delete_matching_console_histories(compute, compartment_id, instance_id, display_name)
            history = capture_history(compute, instance_id, display_name)
            history_id = history.id
            wait_for_capture(compute, history_id, args.timeout)

        console_text, byte_count = download_history(compute, history_id)

        cleanedLines = [
            line.replace('�','')
            for line 
            # in strip_escape_sequences(console_text).splitlines()
            in console_text.splitlines()
            if line.strip()
            and not "(Reading database ..." in line
            ]
        cleanedText = "\n".join(cleanedLines)

        weCanExit = not args.wait

        ciTargetLine = next((
            l for l in cleanedLines
            if "cloud-init" in l.lower()
            and "finished at" in l.lower()
            and " up " in l.lower()
            and l.lower().endswith("seconds")
        ), None)
        if ciTargetLine:

            ciDurationMatch = re.search(r"\bUp\s+(\d+(?:\.\d+)?)\s+seconds\s*$", ciTargetLine, re.IGNORECASE)
            ciDuration = float(ciDurationMatch.group(1)) if ciDurationMatch else None

            print(f"Cloud-init target reached in {ciDuration}s", file=sys.stdout)
            if args.wait:
                weCanExit = True

        sep =   [
                "#",
                "#"*132,
                "#",
                ]
        extra = "\n".join(
            [
                *sep,
                "# End of console history",
                *sep,
                f"# Time : {now}",
                f"# TZ   : {vm_timezone}",
                f"# Size : {len(cleanedText):,} bytes",
                *sep
            ]
        )

        cleanedText += "\n" + extra
        # print (f"Original : {len(console_text):<10,}")
        # print (f"Cleaned  : {len(cleanText):<10,}")
        if output_file.exists():
            suffixes = output_file.suffixes
            suffixes.append('.backup')
            backupFile = Path(output_file.with_suffix("".join(suffixes)))
            if backupFile.exists():
                backupFile.unlink()
            output_file.rename(backupFile)

        with output_file.open("w", encoding="utf-8", newline="") as handle:
            handle.write(cleanedText)

        # Delete this console history
        delete_console_history(compute, history_id)

        return weCanExit, None

    weCanExit, history_id = doTheHistory(history_id)

    maxSanityLen = len(str(SANITY_BREAKPOINT))
    if args.wait:
        while not weCanExit:
            global SANITY
            SANITY += 1
            if SANITY == SANITY_BREAKPOINT:
                print(f"Reached maximum wait attempts ({SANITY_BREAKPOINT}) for cloud-init.", file=sys.stderr)
                break
            else:
                sanityStr = f"{SANITY:0>{maxSanityLen}}"
                sleepDuration = SLEEP_DURATIONS[SANITY-1]
                print(f"{sanityStr} : {datetime.now().strftime('%H:%M:%S')} : Waiting {sleepDuration:>{MAX_SLEEP_DURATION_LEN}}s for cloud-init to complete{'..'*SANITY}", file=sys.stdout)
                time.sleep(sleepDuration)  # Wait before checking again
            weCanExit, history_id = doTheHistory(history_id)
    else:
        print(output_file)

    return 0


def fixUpJSONException (theException):
    textVal = str(theException)
    try:
        repls = ["{'", "',", " '", "':", ": '"]
        repls = [(r, r.replace("'", '"')) for r in repls]
        for old, new in repls:
            textVal = textVal.replace(old, new)
        return json.dumps(json.loads(textVal), indent=2)
    except json.JSONDecodeError:
        return str(theException)

@oci_retry
def delete_console_history(compute: oci.core.ComputeClient, history_id: str) -> None:
    compute.delete_console_history(history_id)

if __name__ == "__main__":
    # try:
    raise SystemExit(main())
    # except Exception as exc:
    #     print(fixUpJSONException(exc), file=sys.stderr)
    #     raise SystemExit(1)
