For persistence also import { getItem, setItem } from "./storage".
getItem(key: string): Promise<string | null>
setItem(key: string, value: string): Promise<void>
Use JSON.stringify and JSON.parse. Avoid overwriting data before load.
