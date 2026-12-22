// Earth Network (earth-3) minimal client-side crypto for zoo.casino:
// - BN254 Fr & Poseidon2 (exact match to earth-3 & earth-wallet-extension)
// - Bech32m Full Viewing Key (`erthfvk1...`), Incoming Viewing Key (`erthivk1...`),
//   and Shielded Address (`erthz1...`) decoding
// - Blind v2 Payout Note creation (`makeBlindPayoutWithPC`) & FVK trial-decryption
//   (`matchesPayoutNote`) for trustless Vault ticket scanning.

import { chacha20poly1305 } from "@noble/ciphers/chacha";
import { x25519 } from "@noble/curves/ed25519";
import { hkdf } from "@noble/hashes/hkdf";
import { sha256 } from "@noble/hashes/sha256";
import { randomBytes } from "@noble/hashes/utils";
import { bech32m } from "@scure/base";

export const FR_MODULUS =
  21888242871839275222246405745257275088548364400416034343698204186575808495617n;

const CURVE_B = FR_MODULUS - 17n;
const TWO_64 = 1n << 64n;

function frMod(x: bigint): bigint {
  const r = x % FR_MODULUS;
  return r < 0n ? r + FR_MODULUS : r;
}

function frAdd(a: bigint, b: bigint): bigint {
  const s = a + b;
  return s >= FR_MODULUS ? s - FR_MODULUS : s;
}

function frMul(a: bigint, b: bigint): bigint {
  return (a * b) % FR_MODULUS;
}

export function bytesToBigIntBE(bytes: Uint8Array): bigint {
  let out = 0n;
  for (let i = 0; i < bytes.length; i++) {
    out = (out << 8n) | BigInt(bytes[i]);
  }
  return out;
}

export function bigIntToBytesBE(value: bigint, length = 32): Uint8Array {
  if (value < 0n) throw new Error("Negative bigint");
  const out = new Uint8Array(length);
  let v = value;
  for (let i = length - 1; i >= 0; i--) {
    out[i] = Number(v & 0xffn);
    v >>= 8n;
  }
  if (v !== 0n) throw new Error(`Value overflows ${length} bytes`);
  return out;
}

export function frFromBytesStrict(bytes: Uint8Array): bigint {
  if (bytes.length !== 32) throw new Error(`Expected 32-byte Fr, got ${bytes.length}`);
  const v = bytesToBigIntBE(bytes);
  if (v >= FR_MODULUS) throw new Error("Non-canonical Fr");
  return v;
}

export function frToBytes(x: bigint): Uint8Array {
  return bigIntToBytesBE(frMod(x), 32);
}

function frTag(ascii: string): bigint {
  return frMod(bytesToBigIntBE(new TextEncoder().encode(ascii)));
}

export function randomFr(): bigint {
  return frMod(bytesToBigIntBE(randomBytes(64)));
}

export function concatBytes(...arrays: Uint8Array[]): Uint8Array {
  const total = arrays.reduce((s, a) => s + a.length, 0);
  const out = new Uint8Array(total);
  let offset = 0;
  for (const a of arrays) {
    out.set(a, offset);
    offset += a.length;
  }
  return out;
}

export function u64ToBytesBE(v: bigint | number): Uint8Array {
  return bigIntToBytesBE(BigInt(v), 8);
}

export function u32ToBytesBE(v: number): Uint8Array {
  return bigIntToBytesBE(BigInt(v >>> 0), 4);
}

export function bytesToBase64(bytes: Uint8Array): string {
  let bin = "";
  for (let i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
  return btoa(bin);
}

export function base64ToBytes(b64: string): Uint8Array {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

function eqBytes(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
  return true;
}

function isAllZero(bytes: Uint8Array): boolean {
  let acc = 0;
  for (let i = 0; i < bytes.length; i++) acc |= bytes[i];
  return acc === 0;
}

// MARK: - Poseidon2 (BN254, t=4, d=5, 8 full + 56 partial rounds)

const DIAG: readonly [bigint, bigint, bigint, bigint] = [
  7626475329478847982857743246276194948757851985510858890691733676098590062311n,
  5498568565063849786384470689962419967523752476452646391422913716315471115275n,
  148936322117705719734052984176402258788283488576388928671173547788498414613n,
  15456385653678559339152734484033356164266089951521103188900320352052358038155n,
];

const RC: readonly (readonly [bigint, bigint, bigint, bigint])[] = [
  [11633431549750490989983886834189948010834808234699737327785600195936805266405n, 17353750182810071758476407404624088842693631054828301270920107619055744005334n, 11575173631114898451293296430061690731976535592475236587664058405912382527658n, 9724643380371653925020965751082872123058642683375812487991079305063678725624n],
  [20936725237749945635418633443468987188819556232926135747685274666391889856770n, 6427758822462294912934022562310355233516927282963039741999349770315205779230n, 16782979953202249973699352594809882974187694538612412531558950864304931387798n, 8979171037234948998646722737761679613767384188475887657669871981433930833742n],
  [5428827536651017352121626533783677797977876323745420084354839999137145767736n, 507241738797493565802569310165979445570507129759637903167193063764556368390n, 6711578168107599474498163409443059675558516582274824463959700553865920673097n, 2197359304646916921018958991647650011119043556688567376178243393652789311643n],
  [4634703622846121403803831560584049007806112989824652272428991253572845447400n, 17008376818199175111793852447685303011746023680921106348278379453039148937791n, 18430784755956196942937899353653692286521408688385681805132578732731487278753n, 4573768376486344895797915946239137669624900197544620153250805961657870918727n],
  [5624865188680173294191042415227598609140934495743721047183803859030618890703n, 0n, 0n, 0n],
  [8228252753786907198149068514193371173033070694924002912950645971088002709521n, 0n, 0n, 0n],
  [17586714789554691446538331362711502394998837215506284064347036653995353304693n, 0n, 0n, 0n],
  [12985198716830497423350597750558817467658937953000235442251074063454897365701n, 0n, 0n, 0n],
  [13480076116139680784838493959937969792577589073830107110893279354229821035984n, 0n, 0n, 0n],
  [480609231761423388761863647137314056373740727639536352979673303078459561332n, 0n, 0n, 0n],
  [19503345496799249258956440299354839375920540225688429628121751361906635419276n, 0n, 0n, 0n],
  [16837818502122887883669221005435922946567532037624537243846974433811447595173n, 0n, 0n, 0n],
  [5492108497278641078569490709794391352213168666744080628008171695469579703581n, 0n, 0n, 0n],
  [11365311159988448419785032079155356000691294261495515880484003277443744617083n, 0n, 0n, 0n],
  [13876891705632851072613751905778242936713392247975808888614530203269491723653n, 0n, 0n, 0n],
  [10660388389107698747692475159023710744797290186015856503629656779989214850043n, 0n, 0n, 0n],
  [18876318870401623474401728758498150977988613254023317877612912724282285739292n, 0n, 0n, 0n],
  [15543349138237018307536452195922365893694804703361435879256942490123776892424n, 0n, 0n, 0n],
  [2839988449157209999638903652853828318645773519300826410959678570041742458201n, 0n, 0n, 0n],
  [7566039810305694135184226097163626060317478635973510706368412858136696413063n, 0n, 0n, 0n],
  [6344830340705033582410486810600848473125256338903726340728639711688240744220n, 0n, 0n, 0n],
  [12475357769019880256619207099578191648078162511547701737481203260317463892731n, 0n, 0n, 0n],
  [13337401254840718303633782478677852514218549070508887338718446132574012311307n, 0n, 0n, 0n],
  [21161869193849404954234950798647336336709035097706159414187214758702055364571n, 0n, 0n, 0n],
  [20671052961616073313397254362345395594858011165315285344464242404604146448678n, 0n, 0n, 0n],
  [2772189387845778213446441819361180378678387127454165972767013098872140927416n, 0n, 0n, 0n],
  [3339032002224218054945450150550795352855387702520990006196627537441898997147n, 0n, 0n, 0n],
  [14919705931281848425960108279746818433850049439186607267862213649460469542157n, 0n, 0n, 0n],
  [17056699976793486403099510941807022658662936611123286147276760381688934087770n, 0n, 0n, 0n],
  [16144580075268719403964467603213740327573316872987042261854346306108421013323n, 0n, 0n, 0n],
  [15582343953927413680541644067712456296539774919658221087452235772880573393376n, 0n, 0n, 0n],
  [17528510080741946423534916423363640132610906812668323263058626230135522155749n, 0n, 0n, 0n],
  [3190600034239022251529646836642735752388641846393941612827022280601486805721n, 0n, 0n, 0n],
  [8463814172152682468446984305780323150741498069701538916468821815030498611418n, 0n, 0n, 0n],
  [16533435971270903741871235576178437313873873358463959658178441562520661055273n, 0n, 0n, 0n],
  [11845696835505436397913764735273748291716405946246049903478361223369666046634n, 0n, 0n, 0n],
  [18391057370973634202531308463652130631065370546571735004701144829951670507215n, 0n, 0n, 0n],
  [262537877325812689820791215463881982531707709719292538608229687240243203710n, 0n, 0n, 0n],
  [2187234489894387585309965540987639130975753519805550941279098789852422770021n, 0n, 0n, 0n],
  [19189656350920455659006418422409390013967064310525314160026356916172976152967n, 0n, 0n, 0n],
  [15839474183930359560478122372067744245080413846070743460407578046890458719219n, 0n, 0n, 0n],
  [1805019124769763805045852541831585930225376844141668951787801647576910524592n, 0n, 0n, 0n],
  [323592203814803486950280155834638828455175703393817797003361354810251742052n, 0n, 0n, 0n],
  [9780393509796825017346015868945480913627956475147371732521398519483580624282n, 0n, 0n, 0n],
  [14009429785059642386335012561867511048847749030947687313594053997432177705759n, 0n, 0n, 0n],
  [13749550162460745037234826077137388777330401847577727796245150843898019635981n, 0n, 0n, 0n],
  [19497187499283431845443758879472819384797584633472792651343926414232528405311n, 0n, 0n, 0n],
  [3708428802547661961864524194762556064568867603968214870300574294082023305587n, 0n, 0n, 0n],
  [1339414413482882567499652761996854155383863472782829777976929310155400981782n, 0n, 0n, 0n],
  [6396261245879814100794661157306877072718690153118140891315137894471052482309n, 0n, 0n, 0n],
  [2069661495404347929962833138824526893650803079024564477269192079629046031674n, 0n, 0n, 0n],
  [15793521554502133342917616035884588152451122589545915605459159078589855944361n, 0n, 0n, 0n],
  [17053424498357819626596285492499512504457128907932827007302385782133229252374n, 0n, 0n, 0n],
  [13658536470391360399708067455536748955260723760813498481671323619545320978896n, 0n, 0n, 0n],
  [21546095668130239633971575351786704948662094117932406102037724221634677838565n, 0n, 0n, 0n],
  [21411726238386979516934941789127061362496195649331822900487557574597304399109n, 0n, 0n, 0n],
  [1944776378988765673004063363506638781964264107780425928778257145151172817981n, 0n, 0n, 0n],
  [15590719714223718537172639598316570285163081746016049278954513732528516468773n, 0n, 0n, 0n],
  [1351266421179051765004709939353170430290500926943038391678843253157009556309n, 0n, 0n, 0n],
  [6772476224477167317130064764757502335545080109882028900432703947986275397548n, 0n, 0n, 0n],
  [10670120969725161535937685539136065944959698664551200616467222887025111751992n, 4731853626374224678749618809759140702342195350742653173378450474772131006181n, 14473527495914528513885847341981310373531349450901830749157165104135412062812n, 16937191362061486658876740597821783333355021670608822932942683228741190786143n],
  [5656559696428674390125424316117443507583679061659043998559560535270557939546n, 8897648276515725841133578021896617755369443750194849587616503841335248902806n, 14938684446722672719637788054570691068799510611164812175626676768545923371470n, 15284149043690546115252102390417391226617211133644099356880071475803043461465n],
  [2623479025068612775740107497276979457946709347831661908218182874823658838107n, 6809791961761836061129379546794905411734858375517368211894790874813684813988n, 2417620338751920563196799065781703780495622795713803712576790485412779971775n, 4445143310792944321746901285176579692343442786777464604312772017806735512661n],
  [1429019233589939118995503267516676481141938536269008901607126781291273208629n, 19874283200702583165110559932895904979843482162236139561356679724680604144459n, 13426632171723830006915194799390005513190035492503509233177687891041405113055n, 10582332261829184460912611488470654685922576576939233092337240630493625631748n],
];

function sbox(x: bigint): bigint {
  const x2 = (x * x) % FR_MODULUS;
  const x4 = (x2 * x2) % FR_MODULUS;
  return (x4 * x) % FR_MODULUS;
}

function externalMatrix(s: [bigint, bigint, bigint, bigint]): void {
  const [s0, s1, s2, s3] = s;
  const t0 = frAdd(s0, s1);
  const t1 = frAdd(s2, s3);
  const t2 = frAdd(frAdd(s1, s1), t1);
  const t3 = frAdd(frAdd(s3, s3), t0);
  let t4 = frAdd(t1, t1);
  t4 = frAdd(t4, t4);
  t4 = frAdd(t4, t3);
  let t5 = frAdd(t0, t0);
  t5 = frAdd(t5, t5);
  t5 = frAdd(t5, t2);
  s[0] = frAdd(t3, t5);
  s[1] = t5;
  s[2] = frAdd(t2, t4);
  s[3] = t4;
}

function internalMatrix(s: [bigint, bigint, bigint, bigint]): void {
  const sum = frAdd(frAdd(s[0], s[1]), frAdd(s[2], s[3]));
  s[0] = frAdd(frMul(DIAG[0], s[0]), sum);
  s[1] = frAdd(frMul(DIAG[1], s[1]), sum);
  s[2] = frAdd(frMul(DIAG[2], s[2]), sum);
  s[3] = frAdd(frMul(DIAG[3], s[3]), sum);
}

function permute(s: [bigint, bigint, bigint, bigint]): void {
  externalMatrix(s);
  for (let r = 0; r < 4; r++) {
    const c = RC[r];
    s[0] = sbox(frAdd(s[0], c[0]));
    s[1] = sbox(frAdd(s[1], c[1]));
    s[2] = sbox(frAdd(s[2], c[2]));
    s[3] = sbox(frAdd(s[3], c[3]));
    externalMatrix(s);
  }
  for (let r = 4; r < 60; r++) {
    s[0] = sbox(frAdd(s[0], RC[r][0]));
    internalMatrix(s);
  }
  for (let r = 60; r < 64; r++) {
    const c = RC[r];
    s[0] = sbox(frAdd(s[0], c[0]));
    s[1] = sbox(frAdd(s[1], c[1]));
    s[2] = sbox(frAdd(s[2], c[2]));
    s[3] = sbox(frAdd(s[3], c[3]));
    externalMatrix(s);
  }
}

export function poseidon2Hash(inputs: readonly bigint[]): bigint {
  const s: [bigint, bigint, bigint, bigint] = [
    0n,
    0n,
    0n,
    frMul(BigInt(inputs.length), TWO_64),
  ];
  let c0 = 0n;
  let c1 = 0n;
  let c2 = 0n;
  let n = 0;

  const duplex = () => {
    if (n < 1) c0 = 0n;
    if (n < 2) c1 = 0n;
    if (n < 3) c2 = 0n;
    s[0] = frAdd(s[0], c0);
    s[1] = frAdd(s[1], c1);
    s[2] = frAdd(s[2], c2);
    permute(s);
  };

  for (let i = 0; i < inputs.length; i++) {
    const x = frMod(inputs[i]);
    if (n === 3) {
      duplex();
      c0 = x;
      n = 1;
    } else {
      if (n === 0) c0 = x;
      else if (n === 1) c1 = x;
      else c2 = x;
      n += 1;
    }
  }
  duplex();
  return s[0];
}

// MARK: - Domain Tags & Viewing Key Decoders

const TAG_OWNER = frTag("earth.owner");
const TAG_PC = frTag("earth.pc");
const SALT_V2 = new TextEncoder().encode("earth.note.v2");
const ZERO_NONCE = new Uint8Array(12);
const SHIELDED_VERSION = 0x01;

function isOnGrumpkin(x: bigint, y: bigint): boolean {
  if (x === 0n && y === 0n) return false;
  const lhs = frMul(y, y);
  const rhs = frAdd(frMul(frMul(x, x), x), CURVE_B);
  return lhs === rhs;
}

function decodeBech32m(input: string, expectedHrp: string, expectedLen: number): Uint8Array {
  const s = input.trim();
  if (!s) throw new Error(`Empty ${expectedHrp}`);
  const decoded = bech32m.decode(s.toLowerCase() as `${string}1${string}`, false);
  if (decoded.prefix !== expectedHrp) {
    throw new Error(`Invalid HRP: expected ${expectedHrp}, got ${decoded.prefix}`);
  }
  const bytes = new Uint8Array(bech32m.fromWords(decoded.words));
  if (bytes.length !== expectedLen || bytes[0] !== SHIELDED_VERSION) {
    throw new Error(`Invalid ${expectedHrp} payload`);
  }
  return bytes;
}

export interface DecodedViewingKey {
  ownerPk: bigint;
  ek: Uint8Array;
  ekPub: Uint8Array;
  shieldedAddress: string;
}

export interface DecodedShieldedAddr {
  ownerPk: bigint;
  ekPub: Uint8Array;
}

export function encodeShieldedAddress(ownerPk: bigint, ekPub: Uint8Array): string {
  const payload = concatBytes(new Uint8Array([SHIELDED_VERSION]), frToBytes(ownerPk), ekPub);
  return bech32m.encode("erthz", bech32m.toWords(payload), false);
}

export function decodeShieldedAddress(addr: string): DecodedShieldedAddr {
  const bytes = decodeBech32m(addr, "erthz", 65);
  return {
    ownerPk: frFromBytesStrict(bytes.slice(1, 33)),
    ekPub: bytes.slice(33, 65),
  };
}

export function decodeFullViewingKey(fvk: string): DecodedViewingKey {
  const bytes = decodeBech32m(fvk, "erthfvk", 161);
  const akX = frFromBytesStrict(bytes.slice(1, 33));
  const akY = frFromBytesStrict(bytes.slice(33, 65));
  if (!isOnGrumpkin(akX, akY)) throw new Error("Invalid Grumpkin ak point");
  const nk = frFromBytesStrict(bytes.slice(65, 97));
  const ek = bytes.slice(97, 129);
  const ownerPk = poseidon2Hash([TAG_OWNER, akX, akY, nk]);
  const ekPub = x25519.getPublicKey(ek);
  return {
    ownerPk,
    ek,
    ekPub,
    shieldedAddress: encodeShieldedAddress(ownerPk, ekPub),
  };
}

export function decodeIncomingViewingKey(ivk: string): DecodedViewingKey {
  const bytes = decodeBech32m(ivk, "erthivk", 65);
  const ownerPk = frFromBytesStrict(bytes.slice(1, 33));
  const ek = bytes.slice(33, 65);
  const ekPub = x25519.getPublicKey(ek);
  return {
    ownerPk,
    ek,
    ekPub,
    shieldedAddress: encodeShieldedAddress(ownerPk, ekPub),
  };
}

export function decodeAnyViewingKey(fvk?: string | null, ivk?: string | null): DecodedViewingKey | null {
  if (fvk) {
    try {
      return decodeFullViewingKey(fvk);
    } catch {
      // fall through
    }
  }
  if (ivk) {
    try {
      return decodeIncomingViewingKey(ivk);
    } catch {
      // fall through
    }
  }
  return null;
}

// MARK: - Blind v2 Payout Note & FVK Trial Decryption

export function notePc(ownerPk: bigint, rho: bigint, rcm: bigint): bigint {
  return poseidon2Hash([TAG_PC, ownerPk, rho, rcm]);
}

function padMemo64(memo: string): Uint8Array {
  const raw = new TextEncoder().encode(memo);
  const out = new Uint8Array(64);
  out.set(raw.subarray(0, 64), 0);
  return out;
}

export interface BlindPayoutNote {
  pcBytes: Uint8Array;
  ciphertextBytes: Uint8Array;
}

/**
 * Creates a fresh blind v2 payout note `(payout_pc, payout_ciphertext)` (32B + 177B)
 * encrypted to the recipient's shielded `(ownerPk, ekPub)`.
 */
export function makeBlindPayoutWithPC(
  ownerPk: bigint,
  ekPub: Uint8Array,
  memo = "",
): BlindPayoutNote {
  const rho = randomFr();
  const rcm = randomFr();
  const pc = notePc(ownerPk, rho, rcm);
  const pcBytes = frToBytes(pc);

  const esk = randomBytes(32);
  const epk = x25519.getPublicKey(esk);
  const shared = x25519.getSharedSecret(esk, ekPub);
  if (isAllZero(shared)) throw new Error("Low-order recipient public key");
  const key = hkdf(sha256, shared, SALT_V2, epk, 32);
  const pt = concatBytes(
    new Uint8Array([0x02]),
    frToBytes(rho),
    frToBytes(rcm),
    padMemo64(memo),
  );
  const sealed = chacha20poly1305(key, ZERO_NONCE).encrypt(pt);
  const ciphertextBytes = concatBytes(epk, sealed);
  return { pcBytes, ciphertextBytes };
}

/**
 * Trustless FVK/IVK trial-decryption of an on-chain encrypted lottery ticket's
 * `(payout_pc, payout_ciphertext)` to test ownership without revealing identity.
 */
export function matchesPayoutNote(
  payoutPC: Uint8Array,
  payoutCiphertext: Uint8Array,
  ek: Uint8Array,
  ownerPk: bigint,
): boolean {
  if (payoutPC.length !== 32 || payoutCiphertext.length !== 177) return false;
  const epk = payoutCiphertext.subarray(0, 32);
  let shared: Uint8Array;
  try {
    shared = x25519.getSharedSecret(ek, epk);
  } catch {
    return false;
  }
  if (isAllZero(shared)) return false;
  const key = hkdf(sha256, shared, SALT_V2, epk, 32);
  let pt: Uint8Array;
  try {
    pt = chacha20poly1305(key, ZERO_NONCE).decrypt(payoutCiphertext.subarray(32));
  } catch {
    return false;
  }
  if (pt.length !== 129 || pt[0] !== 0x02) return false;
  try {
    const rho = frFromBytesStrict(pt.subarray(1, 33));
    const rcm = frFromBytesStrict(pt.subarray(33, 65));
    const derived = frToBytes(notePc(ownerPk, rho, rcm));
    return eqBytes(derived, payoutPC);
  } catch {
    return false;
  }
}
