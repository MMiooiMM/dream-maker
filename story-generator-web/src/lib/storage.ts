import Dexie, { type EntityTable } from 'dexie'
import type { StoryConfig } from '@/types'

/** IndexedDB database for story configurations */
const db = new Dexie('StoryGeneratorDB') as Dexie & {
  stories: EntityTable<StoryConfig, 'id'>
}

db.version(1).stores({
  stories: 'id, title, templateId, createdAt, updatedAt',
})

export { db }

// ============================================================
// CRUD operations
// ============================================================

export async function saveStory(story: StoryConfig): Promise<void> {
  try {
    story.updatedAt = new Date().toISOString()
    await db.stories.put(story)
  } catch (err) {
    console.error('Failed to save story:', err)
  }
}

export async function loadStory(id: string): Promise<StoryConfig | undefined> {
  try {
    return await db.stories.get(id)
  } catch (err) {
    console.error('Failed to load story:', err)
    return undefined
  }
}

export async function listStories(): Promise<StoryConfig[]> {
  try {
    return await db.stories.orderBy('updatedAt').reverse().toArray()
  } catch (err) {
    console.error('Failed to list stories:', err)
    return []
  }
}

export async function deleteStory(id: string): Promise<void> {
  try {
    await db.stories.delete(id)
  } catch (err) {
    console.error('Failed to delete story:', err)
  }
}

export async function duplicateStory(id: string, newId: string): Promise<StoryConfig | undefined> {
  try {
    const original = await db.stories.get(id)
    if (!original) return undefined
    const copy: StoryConfig = {
      ...structuredClone(original),
      id: newId,
      title: `${original.title} (副本)`,
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    }
    await db.stories.put(copy)
    return copy
  } catch (err) {
    console.error('Failed to duplicate story:', err)
    return undefined
  }
}

// ============================================================
// LocalStorage preferences
// ============================================================

const PREFS_KEY = 'story-generator-prefs'

export interface UserPreferences {
  lastOpenedStoryId?: string
  recentStoryIds: string[]
  sidebarCollapsed: boolean
}

const defaultPrefs: UserPreferences = {
  recentStoryIds: [],
  sidebarCollapsed: false,
}

export function loadPreferences(): UserPreferences {
  try {
    const raw = localStorage.getItem(PREFS_KEY)
    if (!raw) return { ...defaultPrefs }
    return { ...defaultPrefs, ...JSON.parse(raw) }
  } catch {
    return { ...defaultPrefs }
  }
}

export function savePreferences(prefs: Partial<UserPreferences>): void {
  const current = loadPreferences()
  const merged = { ...current, ...prefs }
  localStorage.setItem(PREFS_KEY, JSON.stringify(merged))
}

export function addRecentStory(storyId: string): void {
  const prefs = loadPreferences()
  const recent = [storyId, ...prefs.recentStoryIds.filter(id => id !== storyId)].slice(0, 10)
  savePreferences({ recentStoryIds: recent, lastOpenedStoryId: storyId })
}
