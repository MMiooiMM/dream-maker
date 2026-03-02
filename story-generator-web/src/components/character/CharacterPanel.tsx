import { useStoryStore } from '@/stores/storyStore'
import OptionCard from '@/components/ui/OptionCard'
import {
  RELATIONSHIP_START_OPTIONS,
  PAIRING_TYPE_OPTIONS,
} from '@/data/templates'
import type {
  RelationshipStart,
  IntensityLevel,
  SupportingCharacter,
  PairingType,
} from '@/types'
import { cn } from '@/lib/utils'
import CharacterCard from './CharacterCard'
import SupportingCharacterCard from './SupportingCharacterCard'

export default function CharacterPanel() {
  const story = useStoryStore(s => s.story)
  const updateMale = useStoryStore(s => s.updateMaleCharacter)
  const updateFemale = useStoryStore(s => s.updateFemaleCharacter)
  const updateRelationship = useStoryStore(s => s.updateRelationship)
  const addSupporting = useStoryStore(s => s.addSupportingCharacter)
  const updateSupporting = useStoryStore(s => s.updateSupportingCharacter)
  const removeSupporting = useStoryStore(s => s.removeSupportingCharacter)
  const setPairingType = useStoryStore(s => s.setPairingType)

  if (!story) return null

  const pairing = story.pairingType ?? 'male-female'
  const pairingLabels = PAIRING_TYPE_OPTIONS.find(p => p.value === pairing)?.labels ?? { a: '男主', b: '女主' }
  const aboEnabled = story.aboEnabled ?? false

  const addNewSupportingCharacter = () => {
    addSupporting({
      id: `sc-${Date.now()}`,
      name: '',
      type: 'other',
      initialRelationTarget: 'male',
      initialRelation: 'acquaintance',
      description: '',
    })
  }

  return (
    <div className="px-4 py-6 sm:p-6 max-w-6xl mx-auto space-y-6 sm:space-y-8">
      <div className="text-center space-y-2">
        <h2 className="text-2xl font-bold">👤 角色設定</h2>
        <p className="text-muted-foreground">設定男主、女主的基本資訊、性格與資源</p>
      </div>

      {/* Pairing type selector */}
      <div className="border border-border rounded-lg p-4 bg-card space-y-3">
        <h3 className="font-medium text-sm">💞 配對模式</h3>
        <div className="flex gap-2 flex-wrap">
          {PAIRING_TYPE_OPTIONS.map(opt => (
            <button
              key={opt.value}
              onClick={() => setPairingType(opt.value as PairingType)}
              className={cn(
                'px-4 py-2 rounded-full text-sm border transition-all',
                pairing === opt.value
                  ? 'bg-primary text-primary-foreground border-primary'
                  : 'bg-muted text-muted-foreground border-transparent hover:border-border'
              )}
            >
              {opt.emoji} {opt.label}
            </button>
          ))}
        </div>
      </div>

      {/* Male & Female side by side */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <CharacterCard
          character={story.characters.male}
          label={pairingLabels.a}
          genre={story.world.genre}
          aboEnabled={aboEnabled}
          onUpdate={updateMale}
        />
        <CharacterCard
          character={story.characters.female}
          label={pairingLabels.b}
          genre={story.world.genre}
          aboEnabled={aboEnabled}
          onUpdate={updateFemale}
        />
      </div>

      {/* Relationship */}
      <div className="border border-border rounded-lg p-5 space-y-5 bg-card">
        <h3 className="font-bold text-lg">💞 關係設定</h3>

        <div className="space-y-3">
          <label className="text-sm font-medium">關係起點</label>
          <div className="grid grid-cols-3 md:grid-cols-5 gap-2">
            {RELATIONSHIP_START_OPTIONS.map(opt => (
              <OptionCard
                key={opt.value}
                selected={story.relationship.start === opt.value}
                onClick={() => updateRelationship({ start: opt.value as RelationshipStart })}
                icon={(opt as { emoji?: string }).emoji}
                label={opt.label}
                className="py-2"
              />
            ))}
          </div>
        </div>

        <div className="space-y-3">
          <label className="text-sm font-medium">關係張力</label>
          <div className="grid grid-cols-3 gap-2">
            {(['low', 'medium', 'high'] as IntensityLevel[]).map(level => (
              <OptionCard
                key={level}
                selected={story.relationship.tension === level}
                onClick={() => updateRelationship({ tension: level })}
                label={{ low: '低', medium: '中', high: '高' }[level]}
                className="py-2"
              />
            ))}
          </div>
        </div>
      </div>

      {/* Supporting Cast */}
      <div className="border border-border rounded-lg p-5 space-y-5 bg-card">
        <div className="flex items-center justify-between">
          <h3 className="font-bold text-lg">🎭 配角設定</h3>
          <button
            onClick={addNewSupportingCharacter}
            className="px-3 py-1.5 rounded-md text-xs bg-primary text-primary-foreground hover:bg-primary/90 transition-colors"
          >
            + 新增配角
          </button>
        </div>

        {(story.supportingCast ?? []).length === 0 && (
          <p className="text-sm text-muted-foreground text-center py-4">
            尚未新增配角。第三人、助力者、反派等可在此設定。
          </p>
        )}

        <div className="space-y-4">
          {(story.supportingCast ?? []).map((char: SupportingCharacter) => (
            <SupportingCharacterCard
              key={char.id}
              char={char}
              genre={story.world.genre}
              pairingLabels={pairingLabels}
              onUpdate={(data) => updateSupporting(char.id, data)}
              onRemove={() => removeSupporting(char.id)}
              aboEnabled={aboEnabled}
            />
          ))}
        </div>
      </div>
    </div>
  )
}
