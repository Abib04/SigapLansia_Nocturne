import {randomUUID} from "node:crypto";

// Single-process service. A restart or any committed change invalidates client stamps.
let value = randomUUID();
export function revision() { return value; }
export function invalidate() { value = randomUUID(); }
