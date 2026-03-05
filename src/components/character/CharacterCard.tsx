import OptionCard from '@/components/ui/OptionCard'
import TraitAllocator from '@/components/ui/TraitAllocator'
import ResourceBar from '@/components/ui/ResourceBar'
import {
  AGE_RANGE_OPTIONS,
  ROLE_OPTIONS,
  ATTITUDE_OPTIONS,
  TRAUMA_OPTIONS,
  ABO_SECOND_GENDER_OPTIONS,
  ABO_ALPHA_RANK_OPTIONS,
  ABO_OMEGA_SENSITIVITY_OPTIONS,
  ABO_BETA_VARIANT_OPTIONS,
} from '@/data/templates'
import resourcesData from '@shared/story-config/resources.json'
import type {
  Character,
  AgeRange,
  CharacterRole,
  InitialAttitude,
  CoreTrauma,
  TraitAllocation,
  AboSecondGender,
  AboAlphaRank,
  AboOmegaSensitivity,
  AboBetaVariant,
} from '@/types'
import { cn } from '@/lib/utils'

// ============================================================
// Resource impact data helpers
// ============================================================

type ImpactEntry = { nameZh: string; color: string; description: string; impact: { low: string; mid: string; high: string } }
type ResourcesJson = typeof resourcesData

function getEmotionalInfo(key: keyof ResourcesJson['emotional']): ImpactEntry {
  return resourcesData.emotional[key] as ImpactEntry
}
function getSocialInfo(key: keyof ResourcesJson['social']): ImpactEntry {
  return resourcesData.social[key] as ImpactEntry
}
function getAbilityInfo(key: keyof ResourcesJson['ability']): ImpactEntry {
  return resourcesData.ability[key] as ImpactEntry
}
const infoInfo = resourcesData.information as ImpactEntry

export default function CharacterCard({
  character,
  label,
  genre,
  aboEnabled,
  onUpdate,
}: {
  character: Character
  label: string
  genre: string
  aboEnabled: boolean
  onUpdate: (data: Partial<Character>) => void
}) {
  const roles = ROLE_OPTIONS[genre] ?? ROLE_OPTIONS['wealthy']

  return (
    <div className="border border-border rounded-lg p-5 space-y-5 bg-card">
      <h3 className="font-bold text-lg">{label}</h3>

      {/* Name */}
      <div className="space-y-1">
        <label className="text-sm font-medium">姓名</label>
        <input
          type="text"
          value={character.name}
          onChange={e => onUpdate({ name: e.target.value })}
          placeholder={label === '男主' ? '例：沈霆' : '例：蘇暖'}
          className="w-full px-3 py-2 rounded-md border border-border bg-background text-sm outline-none focus:border-primary"
        />
      </div>

      {/* Nickname */}
      <div className="space-y-1">
        <label className="text-sm font-medium">綽號 <span className="text-muted-foreground font-normal">（可選）</span></label>
        <input
          type="text"
          value={character.nickname ?? ''}
          onChange={e => onUpdate({ nickname: e.target.value || undefined })}
          placeholder="例：小暖、霆爺"
          className="w-full px-3 py-2 rounded-md border border-border bg-background text-sm outline-none focus:border-primary"
        />
      </div>

      {/* ABO Second Gender (only shown when ABO is enabled) */}
      {aboEnabled && (
        <div className="space-y-2">
          <label className="text-sm font-medium">🧬 第二性別</label>
          <div className="flex gap-2">
            {ABO_SECOND_GENDER_OPTIONS.map(opt => (
              <button
                key={opt.value}
                onClick={() => onUpdate({
                  aboSecondGender: opt.value as AboSecondGender,
                  aboAlphaRank: undefined,
                  aboOmegaSensitivity: undefined,
                  aboBetaVariant: undefined,
                })}
                className={cn(
                  'flex-1 px-2 py-1.5 rounded-md text-xs border transition-all',
                  character.aboSecondGender === opt.value
                    ? 'bg-primary text-primary-foreground border-primary'
                    : 'bg-muted text-muted-foreground border-transparent hover:border-border'
                )}
              >
                {opt.emoji} {opt.label}
              </button>
            ))}
          </div>

          {character.aboSecondGender === 'alpha' && (
            <div className="space-y-1.5">
              <span className="text-xs text-muted-foreground">Alpha 強弱</span>
              <div className="flex gap-2">
                {ABO_ALPHA_RANK_OPTIONS.map(opt => (
                  <button
                    key={opt.value}
                    onClick={() => onUpdate({ aboAlphaRank: opt.value as AboAlphaRank })}
                    className={cn(
                      'flex-1 px-2 py-1.5 rounded-md text-xs border transition-all',
                      character.aboAlphaRank === opt.value
                        ? 'bg-primary text-primary-foreground border-primary'
                        : 'bg-muted text-muted-foreground border-transparent hover:border-border'
                    )}
                  >
                    {opt.emoji} {opt.label}
                  </button>
                ))}
              </div>
            </div>
          )}

          {character.aboSecondGender === 'omega' && (
            <div className="space-y-1.5">
              <span className="text-xs text-muted-foreground">Omega 敏感度</span>
              <div className="flex gap-2">
                {ABO_OMEGA_SENSITIVITY_OPTIONS.map(opt => (
                  <button
                    key={opt.value}
                    onClick={() => onUpdate({ aboOmegaSensitivity: opt.value as AboOmegaSensitivity })}
                    className={cn(
                      'flex-1 px-2 py-1.5 rounded-md text-xs border transition-all',
                      character.aboOmegaSensitivity === opt.value
                        ? 'bg-primary text-primary-foreground border-primary'
                        : 'bg-muted text-muted-foreground border-transparent hover:border-border'
                    )}
                  >
                    {opt.emoji} {opt.label}
                  </button>
                ))}
              </div>
            </div>
          )}

          {character.aboSecondGender === 'beta' && (
            <div className="space-y-1.5">
              <span className="text-xs text-muted-foreground">Beta 變體</span>
              <div className="flex gap-2">
                {ABO_BETA_VARIANT_OPTIONS.map(opt => (
                  <button
                    key={opt.value}
                    onClick={() => onUpdate({ aboBetaVariant: opt.value as AboBetaVariant })}
                    className={cn(
                      'flex-1 px-2 py-1.5 rounded-md text-xs border transition-all',
                      character.aboBetaVariant === opt.value
                        ? 'bg-primary text-primary-foreground border-primary'
                        : 'bg-muted text-muted-foreground border-transparent hover:border-border'
                    )}
                  >
                    {opt.emoji} {opt.label}
                  </button>
                ))}
              </div>
            </div>
          )}
        </div>
      )}

      {/* Age */}
      <div className="space-y-2">
        <label className="text-sm font-medium">年齡段</label>
        <div className="grid grid-cols-2 gap-2">
          {AGE_RANGE_OPTIONS.map(opt => (
            <OptionCard
              key={opt.value}
              selected={character.ageRange === opt.value}
              onClick={() => onUpdate({ ageRange: opt.value as AgeRange })}
              label={opt.label}
              className="py-2"
            />
          ))}
        </div>
      </div>

      {/* Role */}
      <div className="space-y-2">
        <label className="text-sm font-medium">身分</label>
        <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
          {roles.map(opt => (
            <OptionCard
              key={opt.value}
              selected={character.role === opt.value}
              onClick={() => onUpdate({ role: opt.value as CharacterRole })}
              label={opt.label}
              className="py-2"
            />
          ))}
        </div>
      </div>

      {/* Initial Attitude */}
      <div className="space-y-2">
        <label className="text-sm font-medium">初始態度</label>
        <div className="grid grid-cols-3 gap-2">
          {ATTITUDE_OPTIONS.map(opt => (
            <OptionCard
              key={opt.value}
              selected={character.initialAttitude === opt.value}
              onClick={() => onUpdate({ initialAttitude: opt.value as InitialAttitude })}
              icon={opt.emoji}
              label={opt.label}
              className="py-2"
            />
          ))}
        </div>
      </div>

      {/* Core Trauma */}
      <div className="space-y-2">
        <label className="text-sm font-medium">核心創傷</label>
        <div className="grid grid-cols-2 gap-2">
          {TRAUMA_OPTIONS.map(opt => (
            <OptionCard
              key={opt.value}
              selected={character.coreTrauma === opt.value}
              onClick={() => onUpdate({ coreTrauma: opt.value as CoreTrauma })}
              icon={opt.emoji}
              label={opt.label}
              className="py-2"
            />
          ))}
        </div>
      </div>

      {/* Traits */}
      <TraitAllocator
        traits={character.traits}
        maxPoints={20}
        onChange={(traits: TraitAllocation) => onUpdate({ traits })}
      />

      {/* Resources */}
      <div className="space-y-3">
        <h4 className="text-sm font-medium">角色資源</h4>

        <div className="space-y-1">
          <span className="text-xs text-muted-foreground">💕 情感資源</span>
          {(['love', 'trust', 'guilt', 'obsession'] as const).map(key => {
            const info = getEmotionalInfo(key)
            return (
              <ResourceBar
                key={key}
                label={info.nameZh}
                value={character.resources.emotional[key]}
                onChange={v => onUpdate({ resources: { ...character.resources, emotional: { ...character.resources.emotional, [key]: v } } })}
                color="#ec4899"
                description={info.description}
                impactLow={info.impact.low}
                impactMid={info.impact.mid}
                impactHigh={info.impact.high}
              />
            )
          })}
        </div>

        <div className="space-y-1">
          <span className="text-xs text-muted-foreground">👑 社會資源</span>
          {(['wealth', 'power', 'fame', 'connections'] as const).map(key => {
            const info = getSocialInfo(key)
            return (
              <ResourceBar
                key={key}
                label={info.nameZh}
                value={character.resources.social[key]}
                onChange={v => onUpdate({ resources: { ...character.resources, social: { ...character.resources.social, [key]: v } } })}
                color="#f59e0b"
                description={info.description}
                impactLow={info.impact.low}
                impactMid={info.impact.mid}
                impactHigh={info.impact.high}
              />
            )
          })}
        </div>

        <div className="space-y-1">
          <span className="text-xs text-muted-foreground">⚡ 能力資源</span>
          {(['professional', 'action', 'intelligence'] as const).map(key => {
            const info = getAbilityInfo(key)
            return (
              <ResourceBar
                key={key}
                label={info.nameZh}
                value={character.resources.ability[key]}
                onChange={v => onUpdate({ resources: { ...character.resources, ability: { ...character.resources.ability, [key]: v } } })}
                color="#06b6d4"
                description={info.description}
                impactLow={info.impact.low}
                impactMid={info.impact.mid}
                impactHigh={info.impact.high}
              />
            )
          })}
        </div>

        <div className="space-y-1">
          <span className="text-xs text-muted-foreground">🔍 信息資源</span>
          <ResourceBar
            label={infoInfo.nameZh}
            value={character.resources.information}
            onChange={v => onUpdate({ resources: { ...character.resources, information: v } })}
            color="#6366f1"
            description={infoInfo.description}
            impactLow={infoInfo.impact.low}
            impactMid={infoInfo.impact.mid}
            impactHigh={infoInfo.impact.high}
          />
        </div>
      </div>
    </div>
  )
}
