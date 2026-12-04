# OPERAI Clinic ↔ OPERAI Endoscopy: integration contract v1.0

The two apps link through **command-line arguments** and **shared folders**. Neither needs a network or a running server, so the link keeps working when the network is down. The same files can later be posted to a FHIR server or the OPERAI Clinic API without changing the Endoscopy app.

Patients are matched by **UHID**, using the identifier system `urn:operai:uhid`.

## 1. Clinic → Endoscopy

### a) Launch with a patient

```
operai_endoscopy.exe --uhid=OP-000231 --name="Patient Name" --age=58 --sex=M ^
    --type=colon --order=ORD-1042 --phone=98xxxxxxx --referrer="Dr R" ^
    --site="Centre 1" --endoscopist="Dr S"
```

| Argument | Required | Values |
|---|---|---|
| `--uhid` | yes | Hospital number |
| `--type` | no (default `colon`) | `colon`, `egd`, `ercp`, `eus` |
| `--order` | no | Clinic order ID; it is returned in the result |
| `--name --age --sex --phone --referrer --site --endoscopist` | no | `sex` = `M` / `F` |
| `--data` | no | Use a different data folder |

The app opens on the **Capture** screen for that patient. If a procedure with the same `--order` already exists, the app reopens it instead of creating a duplicate.

### b) Order files (worklist)

Write one JSON file per order into the inbox. By default this is `<data>\operai\inbox`; it can be changed in Settings, for example to a shared folder. Write the file under a temporary name and then rename it to `*.json`.

```json
{
  "orderId": "ORD-1042",
  "procedure": "ercp",
  "uhid": "OP-000431",
  "name": "Patient Name",
  "age": 64,
  "sex": "F",
  "phone": "",
  "referrer": "Dr R",
  "site": "Centre 1",
  "endoscopist": "",
  "date": "2026-12-04",
  "notes": "CBD stones on MRCP"
}
```

Only `uhid` and `procedure` (or `type`) are required. The orders appear on the worklist. When the endoscopist clicks **Start procedure**, the file moves to `inbox\done\`.

## 2. Endoscopy → Clinic

When a procedure is finalised (or on **Send to OPERAI Clinic**), one folder is written to the outbox (`<data>\operai\outbox` by default):

```
2026-12-04_OP-000431_PH0RB16SW4TPZVR/
  report.pdf
  images/01.jpg, 02.jpg, …   (images marked "In report", in order)
  result.json
  fhir.json
```

The folder is first written as `.<name>.tmp` and renamed when complete, so **ignore folders that start with a dot**. A folder may be written again if the report is edited and re-sent. `procedureId` stays the same, so update rather than insert.

### result.json (flat, for a simple import)

| Key | Meaning |
|---|---|
| `contract` | `"1.0"` |
| `procedureId` | Stable ID of the procedure in this app |
| `orderId` | Echo of the clinic order ID (empty if none) |
| `uhid`, `name`, `age`, `sex` | Patient |
| `type`, `typeName` | `colon` / `egd` / `ercp` / `eus` and its display name |
| `date`, `time`, `site`, `endoscopist`, `assistant` | |
| `status`, `finalisedAt` | `final` / `draft`, ISO time |
| `fields` | Every structured field, keyed by field code (for example `withdrawal_min`, `adenomas`, `cecum_reached`, `diagnosis`) |
| `fieldLabels` | Display label for each field code |
| `adverseEvents[]` | `type`, `timing` (intra/early/late), `agree` (I–IVb), `asge`, `econ`, `cost`, `days`, `icu`, `aigAgree` label (for example `II-β`), `notes` |
| `followUp` | `h24` and `d30` call results |
| `report` | `"report.pdf"` |
| `images[]` | Relative paths of the images |
| `videos[]` | Recordings: `file` (path in the Endoscopy data folder), `bytes`, `secs`, `at`. Videos are **not** copied, because of their size. |

### fhir.json (FHIR R4 transaction Bundle)

| Resource | Notes |
|---|---|
| `Patient` | Conditional `PUT Patient?identifier=urn:operai:uhid\|<UHID>`, so the existing patient is matched |
| `Procedure` | `code.coding.system = urn:operai:endoscopy-procedure`; status `completed`; performer = endoscopist; reasonCode = indication; complications = adverse events |
| `DiagnosticReport` | status `final` / `preliminary`; `conclusion` = diagnosis; `presentedForm` = `report.pdf` |
| `Observation` × n | One for each recorded field (code = field code, valueQuantity / valueString) |
| `Media` × n | One for each image; `content.url` = `images/NN.jpg`, and the note = landmark tag |

The binary files are referenced by **relative path** inside the package. A FHIR server import needs to upload them first, for example as `Binary` resources, and rewrite the URLs.

## 3. What OPERAI Clinic needs to add

1. **Order button:** on the patient page, either launch the exe with arguments (section 1a) or write an order file (section 1b).
2. **Outbox import:** watch the outbox and read `result.json` (or `fhir.json`) from each folder that doesn't start with a dot. Attach `report.pdf` and the images to the patient by UHID, then move the folder to `outbox\imported\`.

## Versioning

Any change that removes or renames a key raises `contract` to 2.0. New keys may be added in 1.x, so ignore unknown keys.
