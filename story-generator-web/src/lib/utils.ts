import { type ClassValue, clsx } from 'clsx'
import { twMerge } from 'tailwind-merge'

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs))
}

/** Map event blockId prefix to its category */
const BLOCK_PREFIX_TO_CATEGORY: Record<string, string> = {
  rel: 'relationship', mis: 'misunderstanding', ple: 'pleasure',
  pain: 'pain', truth: 'truth', obs: 'obstacle', hook: 'hook',
}

export function countEventCategories(events: { blockId: string }[]): Record<string, number> {
  return events.reduce((acc, ev) => {
    const prefix = ev.blockId.split('-')[0]
    const cat = BLOCK_PREFIX_TO_CATEGORY[prefix] ?? 'relationship'
    acc[cat] = (acc[cat] ?? 0) + 1
    return acc
  }, {} as Record<string, number>)
}
