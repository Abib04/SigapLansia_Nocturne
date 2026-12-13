import { initializeApp } from "firebase-admin/app";
import { demoProject } from "./domain";

initializeApp({projectId: demoProject});
export {getSession, activateMyAccount, registerCaregiver, linkFamily, saveElder} from "./callables/access";
