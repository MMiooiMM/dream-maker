import {
  ROLE_OPTIONS,
  SUPPORTING_CHARACTER_TYPE_OPTIONS,
  THIRD_PARTY_OPTIONS,
  ABO_SECOND_GENDER_OPTIONS,
  ABO_ALPHA_RANK_OPTIONS,
  ABO_OMEGA_SENSITIVITY_OPTIONS,
  ABO_BETA_VARIANT_OPTIONS,
} from '@/data/templates'
import type {
  SupportingCharacter,
  SupportingCharacterType,
  ThirdPartyType,
  CharacterRole,
  AboSecondGender,
  AboAlphaRank,
  AboOmegaSensitivity,
  AboBetaVariant,
} from '@/types'
import { cn } from '@/lib/utils'

const SUPPORTING_RELATION_OPTIONS = [
  { value: 'acquaintance', label: '點頭之交' },
  { value: 'friend', label: '朋友 / 同事' },
  { value: 'family', label: '家人 / 親屬' },
  { value: 'mentor', label: '師長 / 前輩' },
  { value: 'rival', label: '競爭對手' },
  { value: 'benefactor', label: '恩人 / 投資方' },
  { value: 'subordinate', label: '下屬 / 部屬' },
  { value: 'old-flame', label: '舊識 / 舊情人' },
] as const

// ============================================================
// Auto-generate supporting character description
// ============================================================

function generateSupportingDescription(name: string, type: SupportingCharacterType, thirdPartyRole?: ThirdPartyType): string {
  if (!name) return ''
  const typeDescriptions: Record<SupportingCharacterType, string> = {
    'third-party': thirdPartyRole === 'white-moonlight'
      ? `${name}是主角心中遙不可及的白月光，舉手投足間散發著純粹與美好，令人不自覺地仰望，卻始終無法真正擁有。`
      : thirdPartyRole === 'green-tea'
      ? `${name}表面溫柔知性，實則工於心計，善用情緒與話術在主角之間製造誤會，是一個危險的第三者。`
      : thirdPartyRole === 'supporter'
      ? `${name}是主角的好友兼助攻，洞察力強，看穿感情迷霧，在關鍵時刻推動兩人朝正確方向走。`
      : `${name}野心勃勃，以第三者身份介入主角關係，製造衝突，是故事中的反派推手。`,
    'ally': `${name}是主角堅實的後盾，危機時挺身而出，提供資源或情報，是這段感情能走下去的重要支柱。`,
    'antagonist': `${name}與主角立場對立，利用資源與手腕阻礙主角前行，是推動衝突的核心反派之一。`,
    'family': `${name}是主角的家庭成員，對感情走向有深遠影響，既是羈絆也是壓力來源。`,
    'other': `${name}在故事中扮演輔助性角色，以獨特的視角見證主角的成長與感情歷程。`,
  }
  return typeDescriptions[type] ?? `${name}是故事中的重要配角。`
}

// ============================================================
// SupportingCharacterCard
// ============================================================

export default function SupportingCharacterCard({
  char,
  genre,
  pairingLabels,
  onUpdate,
  onRemove,
  aboEnabled,
}: {
  char: SupportingCharacter
  genre: string
  pairingLabels: { a: string; b: string }
  onUpdate: (data: Partial<SupportingCharacter>) => void
  onRemove: () => void
  aboEnabled: boolean
}) {
  const isThirdParty = char.type === 'third-party'
  const roleOptions = ROLE_OPTIONS[genre] ?? ROLE_OPTIONS['wealthy']

  return (
    <div className="border border-border rounded-lg p-4 space-y-4 bg-background">
      <div className="flex items-start justify-between gap-3">
        <div className="flex-1 grid grid-cols-1 sm:grid-cols-2 gap-3">
          {/* Name */}
          <input
            type="text"
            value={char.name}
            onChange={e => onUpdate({ name: e.target.value })}
            placeholder="配角姓名"
            className="px-3 py-2 rounded-md border border-border bg-background text-sm outline-none focus:border-primary"
          />
          {/* Type */}
          <div className="flex gap-1.5 flex-wrap">
            {SUPPORTING_CHARACTER_TYPE_OPTIONS.map(opt => (
              <button
                key={opt.value}
                onClick={() => onUpdate({ type: opt.value as SupportingCharacterType, thirdPartyTarget: undefined, thirdPartyRole: undefined })}
                className={cn(
                  'px-2.5 py-1 rounded-full text-xs border transition-all',
                  char.type === opt.value
                    ? 'bg-primary text-primary-foreground border-primary'
                    : 'bg-muted text-muted-foreground border-transparent hover:border-border'
                )}
              >
                {opt.emoji} {opt.label}
              </button>
            ))}
          </div>
        </div>
        <button
          onClick={onRemove}
          className="text-muted-foreground/50 hover:text-destructive transition-colors text-lg leading-none mt-1"
        >
          ×
        </button>
      </div>

      {/* Third party extras */}
      {isThirdParty && (
        <div className="space-y-3 pl-3 border-l-2 border-primary/20">
          <div className="space-y-1.5">
            <span className="text-xs text-muted-foreground">關聯對象</span>
            <div className="flex gap-2">
              {([
                { value: 'male', label: '男主的第三人' },
                { value: 'female', label: '女主的第三人' },
              ] as const).map(opt => (
                <button
                  key={opt.value}
                  onClick={() => onUpdate({ thirdPartyTarget: opt.value })}
                  className={cn(
                    'px-3 py-1 rounded-full text-xs border transition-all',
                    char.thirdPartyTarget === opt.value
                      ? 'bg-primary text-primary-foreground border-primary'
                      : 'bg-muted text-muted-foreground border-transparent hover:border-border'
                  )}
                >
                  {opt.label}
                </button>
              ))}
            </div>
          </div>
          <div className="space-y-1.5">
            <span className="text-xs text-muted-foreground">角色定位</span>
            <div className="flex gap-2 flex-wrap">
              {THIRD_PARTY_OPTIONS.map(opt => (
                <button
                  key={opt.value}
                  onClick={() => onUpdate({ thirdPartyRole: opt.value as ThirdPartyType })}
                  className={cn(
                    'px-3 py-1 rounded-full text-xs border transition-all',
                    char.thirdPartyRole === opt.value
                      ? 'bg-primary text-primary-foreground border-primary'
                      : 'bg-muted text-muted-foreground border-transparent hover:border-border'
                  )}
                >
                  {opt.emoji} {opt.label}
                </button>
              ))}
            </div>
          </div>
        </div>
      )}

      <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
        <div className="space-y-1.5">
          <label className="text-xs text-muted-foreground">配角身分</label>
          <select
            value={char.identity ?? ''}
            onChange={e => onUpdate({ identity: (e.target.value || undefined) as CharacterRole | undefined })}
            className="w-full px-3 py-2 rounded-md border border-border bg-background text-sm outline-none focus:border-primary"
          >
            <option value="">未設定</option>
            {roleOptions.map(opt => (
              <option key={opt.value} value={opt.value}>{opt.label}</option>
            ))}
          </select>
        </div>

        <div className="space-y-1.5">
          <label className="text-xs text-muted-foreground">初始關係對象</label>
          <select
            value={char.initialRelationTarget ?? 'male'}
            onChange={e => onUpdate({ initialRelationTarget: e.target.value as 'male' | 'female' })}
            className="w-full px-3 py-2 rounded-md border border-border bg-background text-sm outline-none focus:border-primary"
          >
            <option value="male">{pairingLabels.a}</option>
            <option value="female">{pairingLabels.b}</option>
          </select>
        </div>
      </div>

      <div className="space-y-1.5">
        <label className="text-xs text-muted-foreground">與主角的初始關係</label>
        <select
          value={char.initialRelation ?? 'acquaintance'}
          onChange={e => onUpdate({ initialRelation: e.target.value })}
          className="w-full px-3 py-2 rounded-md border border-border bg-background text-sm outline-none focus:border-primary"
        >
          {SUPPORTING_RELATION_OPTIONS.map(opt => (
            <option key={opt.value} value={opt.value}>{opt.label}</option>
          ))}
        </select>
      </div>

      {aboEnabled && (
        <div className="space-y-2">
          <span className="text-xs text-muted-foreground">🧬 第二性別</span>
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
                  char.aboSecondGender === opt.value
                    ? 'bg-primary text-primary-foreground border-primary'
                    : 'bg-muted text-muted-foreground border-transparent hover:border-border'
                )}
              >
                {opt.emoji} {opt.label}
              </button>
            ))}
          </div>

          {char.aboSecondGender === 'alpha' && (
            <div className="space-y-1.5">
              <span className="text-xs text-muted-foreground">Alpha 強弱</span>
              <div className="flex gap-2">
                {ABO_ALPHA_RANK_OPTIONS.map(opt => (
                  <button
                    key={opt.value}
                    onClick={() => onUpdate({ aboAlphaRank: opt.value as AboAlphaRank })}
                    className={cn(
                      'flex-1 px-2 py-1.5 rounded-md text-xs border transition-all',
                      char.aboAlphaRank === opt.value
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

          {char.aboSecondGender === 'omega' && (
            <div className="space-y-1.5">
              <span className="text-xs text-muted-foreground">Omega 敏感度</span>
              <div className="flex gap-2">
                {ABO_OMEGA_SENSITIVITY_OPTIONS.map(opt => (
                  <button
                    key={opt.value}
                    onClick={() => onUpdate({ aboOmegaSensitivity: opt.value as AboOmegaSensitivity })}
                    className={cn(
                      'flex-1 px-2 py-1.5 rounded-md text-xs border transition-all',
                      char.aboOmegaSensitivity === opt.value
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

          {char.aboSecondGender === 'beta' && (
            <div className="space-y-1.5">
              <span className="text-xs text-muted-foreground">Beta 變體</span>
              <div className="flex gap-2">
                {ABO_BETA_VARIANT_OPTIONS.map(opt => (
                  <button
                    key={opt.value}
                    onClick={() => onUpdate({ aboBetaVariant: opt.value as AboBetaVariant })}
                    className={cn(
                      'flex-1 px-2 py-1.5 rounded-md text-xs border transition-all',
                      char.aboBetaVariant === opt.value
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

      {/* Description */}
      <div className="space-y-1.5">
        <div className="flex items-center justify-between">
          <span className="text-xs text-muted-foreground">描述</span>
          <button
            onClick={() => {
              const generated = generateSupportingDescription(char.name, char.type, char.thirdPartyRole)
              if (generated) onUpdate({ description: generated })
            }}
            className="text-xs text-primary hover:underline"
            title="根據姓名與定位自動生成描述"
          >
            ✨ 自動生成描述
          </button>
        </div>
        <textarea
          value={char.description}
          onChange={e => onUpdate({ description: e.target.value })}
          placeholder="配角描述（背景、與主角的關聯、在故事中的作用...）"
          rows={2}
          className="w-full px-3 py-2 rounded-md border border-border bg-background text-sm outline-none focus:border-primary resize-none"
        />
      </div>
    </div>
  )
}
