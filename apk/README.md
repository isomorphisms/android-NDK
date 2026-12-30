# APK construction and distribution boundary

An Android application package combines application-owned metadata with native
artifacts.  This repository records the generic packaging shape; it does not
make every application share one manifest, signer, resource set, SDK policy, or
ABI matrix.

## Checked direct-DEX Activity candidate

IB's native reader needs an `android.app.Activity` subclass and native framework
Views rather than the NativeActivity/JNI shape. Its manifest declares the actual
`Idric.Generated` class emitted from checked Idriç. The reviewed source shape is
bounded to the backend's Activity superclass, original-Bundle superclass
onCreate call, checked handler and existing interface callbacks.

`build-direct-dex-activity.grease` accepts absolute SDK, manifest, resource,
checked DEX and explicit public-test keystore paths, an application-owned package
ID, the expected certificate digest and fresh output. It links SDK34 resources,
adds exactly those candidate DEX bytes, aligns and test-signs the package, checks
its certificate/manifest/launcher and compares the extracted DEX before exposing
the candidate. It refuses missing or mismatched signers and reused output. The
public Wegert fixture is its explicitly bounded test lane; no production/private
key support or signing authority is inferred.

This producer is not independent `build-toolchain-v0` promotion. The caller must
retain checked-source/driver origin and the shared AICI acceptance receipt;
arbitrary historical hand-encoded DEX is not an accepted application input.
Installation, behavior, update identity and physical execution are separate.
The existing NativeActivity packager remains the owner for that different shape.

## Generic package contents

```text
AndroidManifest.xml                  application-owned component declaration
resources                            application-owned presentation resources
lib/<abi>/lib<application>.so        NDK-built native library for each chosen ABI
classes.dex                          optional direct-DEX Android class layer
assets                               application-owned static payload
```

`classes.dex` is optional.  A framework `NativeActivity` package can declare
`android:hasCode="false"` and load its native library directly.  A direct-DEX
package includes an Android-facing class only when the application needs one.

## Recovered tooling and evidence

- [`dex/idric/tests/dex/native-activity/build-apk-from-native-base.sh`](../dex/idric/tests/dex/native-activity/build-apk-from-native-base.sh)
  preserves the direct-DEX overlay harness: begin with a previously built
  native APK payload, replace its class layer with a direct candidate, align,
  sign, and inspect the result.  It is a historical integration harness, not a
  universal application packager.
- Pauli's native-only packaging path records single-ABI APKs and an
  application-owned fail-closed signer.
- Wegert's direct-DEX/JNI path records a three-ABI native library set, direct
  `classes.dex`, APK checks, and ART/JNI acceptance.
- ICK's Android release gate records ABI, linker, ELF, and load-alignment
  qualification, not a generic store-release claim.

The authoritative source locations and exact revisions are in the
[migration inventory](../provenance/migration-inventory.md).

## Distribution

An ABI-specific APK can suit direct download when the target ABI is known.  An
app-store lane may use an AAB or another store-required format, but the
consumer repository must keep its release identity, signing, store metadata,
and acceptance evidence explicit.  A passing host package check, emulator
launch, installed APK, and physical-device behavior are separate evidence
levels.


## Maintained direct NativeActivity packager

`build-nativeactivity-apk.sh` is the maintained generic path for a framework
`android.app.NativeActivity` package whose application code is already an
NDK-built shared library. It invokes Android build-tools directly: `aapt2`,
`zipalign`, and `apksigner`. It does not invoke Gradle, Java, Kotlin, or
`d8`, and by default rejects a finished APK containing DEX.

The consumer supplies its own manifest, package/version identity, SDK bounds,
ABI, signing key metadata, and expected certificate digest. The script never
creates a key and never chooses a fallback signer. It verifies the keystore
certificate before packaging and the finished APK signer, package ID,
`versionCode`, NativeActivity launcher, ABI payload, and APK digest afterward.

Native libraries are stored without ZIP compression and page-aligned to 16 KiB.
The finished signed APK is independently checked for the storage method,
alignment and exact native input bytes. This also supports manifests with
`android:extractNativeLibs="false"`; ordinary four-byte alignment checks skip
compressed entries and do not establish direct native loading. The existing
packager and ZIP-aligner digests bind this policy in the receipt material.
`tests/native-storage.grease` covers direct-loading metadata and a hostile ZIP
tool that silently recompresses the ELF. That refusal must preserve a preceding
verified APK and receipt. Installation remains a separate consumer gate.

Run `apk/tests/run-packager.sh` with the Android SDK/NDK and an explicit test
keystore to exercise the positive path plus missing/wrong-signer hostile cases.

For byte-reproducible packages, supply `SOURCE_DATE_EPOCH` from the consumer's
source commit and repeat that approved value as
`ANDROID_EXPECTED_SOURCE_DATE_EPOCH`. A mismatch fails before packaging.
`ANDROID_SOURCE_COMMIT` must name the exact 40- or 64-hex source revision. The
maintained packager stages resources and assets in bytewise relative-path
order, normalizes their timestamps to the epoch, normalizes files to mode 0644
and directories to 0755, and omits ZIP user/group extra fields. The native
library receives the same epoch and file mode. This opt-in mode requires a
minimum SDK of 24 or newer and explicitly uses APK signature v2 only,
disabling v1, v3 and v4. The consumer still supplies the signer; no new signing
or build authority is introduced. Ordinary calls retain their existing signing
defaults.

Every successful package emits an `android-ndk-nativeactivity-apk-v2` receipt.
Its material identity binds the schema, package and SDK policy, source
revision and epoch, normalization rules, manifest, resource/asset/native
closures, signer certificate, and exact packager, `aapt2`, `zipalign`,
receipt verifier, `apksigner` wrapper and implementation, `android.jar`, and
`zip` bytes. Separate fields record the
unsigned payload, aligned package, and signed APK digests. Paths, attempt IDs,
timestamps outside the approved epoch, and other attempt metadata do not enter
the canonical receipt. The ordered schema is
[`nativeactivity-receipt-v2.schema.tsv`](nativeactivity-receipt-v2.schema.tsv).

Run `verify-nativeactivity-receipt.sh RECEIPT APK` before consuming a pair. It
rejects changed field order, schema or material rows and a receipt whose final
APK digest does not match the supplied APK. APK and receipt publication remain
two filesystem renames, so this verification is required after interruption
or transport as well as after a normal build.

`apk/tests/reproducible.grease MANIFEST NATIVE ABI OUTPUT` exercises distinct
workspace roots, time zones, creation orders, input modes and timestamps. It
also checks resource/native material changes, old-packager and ZIP-metadata
mutants, wrong and invalid epochs, wrong signer, incompatible API floor,
mismatched receipt/APK pairs, and canonical receipt equality across different
attempt IDs. It requires the same explicit SDK and test-signer environment as
the maintained packager. This is a hosted packaging check, not device
acceptance, compiler reproducibility, signer update compatibility, or physical
application behavior.

## Resource and launcher identity continuity

An application may set ANDROID_RES_DIR to an application-owned Android res/
tree; the packager compiles it with aapt2 before linking the manifest. This
preserves launcher icons and string resources without introducing Gradle.

When ANDROID_EXPECTED_LABEL is supplied, the packager extracts
application-label from the finished signed APK and fails if it differs. The
expected label must be supplied from an independently approved application
identity contract, not from a new build's self-description. The observed label
is included in the packager receipt. Other mandatory package ID, signer and
NativeActivity checks remain in force. To prevent delivery of a bad candidate,
the APK is first signed and checked in temporary storage; only then does it
replace the designated output. The caller must still run the independent AICI
producer and version/update gate before publication. The optional identity
input here is defense in depth, not shared policy authorization.

### Declared direct DEX callbacks

`ANDROID_DEX_FILE` is an optional, explicit classes.dex input. It requires
`ANDROID_REQUIRE_NO_DEX=0`; the default policy remains DEX-free. The finished
signed APK must contain exactly those declared bytes, recorded in the receipt.

For an application requiring NativeActivity callback overrides, set
`ANDROID_ACTIVITY_CLASS` to the exact generated class name and supply
`ANDROID_DEX_READER` (an absolute host executable path) and
`ANDROID_DEX_READER_SHA256` (the approved digest from the reader build).
Build the [pinned reader](https://github.com/isomorphisms/dex-reader-ndk/tree/25f4da3ef9f9cdde78065e72c5659bf344dea8ee)
with qualified host ICK and `make check`. Record the digest of `build/read-dex`
before transferring the executable to the packaging job. The packager checks a
private copy against that digest, runs it on the signed APK's extracted DEX,
and requires successful completion plus the exact launcher class definition
with direct parent `Landroid/app/NativeActivity;`. A type reference alone
cannot qualify the launcher. Signing and the independent compiler tests
retain their own dependencies.

The checked `examples/autogenerated/native-view-callback/ClickListener.idric`
plan supplies ordinary View clicks, document-picker results and new intents.
Its methods are native platform boundaries; no application/music state resides
in the adapter.
# Receipt continuity for pre-ICU consolidation

DEX-free packages retain v2. A framework launcher with an explicitly declared
DEX retains v3 and its empty-input marker. A generated subclass uses v4,
binding the launcher, extracted DEX, host reader and launcher verifier to the
material digest. The receipt verifier accepts all three schemas, checks the
APK, and compares the extracted DEX digest for both v3 and v4. Rechecking
an existing receipt does not require the build host's reader binary.

In reproducible mode, DEX receives the same timestamp, file-mode and stripped
ZIP metadata normalization as the native payload. The optional
`ANDROID_TEST_DEX_FILE` qualification input must be an actual emitted callback
fixture; the dependent checked-effects packaging job supplies it from the same
run and source revision. Its changed-byte control tests material identity only.
These checks establish packaging and inheritance, not fresh JNI execution.

The maintained receipt verifier and reproducibility qualifier are implemented
in Grease. `ANDROID_GREASE` must name the verified runtime; CI builds the pinned
Grease revision through Cat Food. The `.sh` verifier/qualifier entries are only
compatibility dispatchers for existing callers. The SDK packager remains the
explicit pre-existing Bash/Android-tools boundary. No owned verification logic
is delegated from Grease to Bash.

## Inspect an unsigned source build

With an absolute qualified host ICK path in `ICK`, run
`make -f apk/unsigned.mk check-unsigned` at the repository root. Then run
`build/inspect-unsigned FILE.apk`. This checks the narrow ZIP32 layout
produced by aapt2, zip -X and zipalign for [SURFER](https://github.com/isomorphismes/algebraic-variety-explorer-mobile).
It accepts contiguous local records with zero alignment padding, an Android
manifest, unique printable paths, and a matching directory. It rejects
META-INF, signing blocks, archive comments, gaps and ambiguous entries.

The caller must still check decompression, alignment, identity, the exact
DEX and native payloads. Use a signature verifier for signed deliveries.
The [independent DEX reader](https://github.com/isomorphisms/dex-reader-ndk)
handles the separate task of reading method bodies in the extracted DEX.
