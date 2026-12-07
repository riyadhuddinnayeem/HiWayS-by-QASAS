import { useState } from 'react'
import { Alert, Badge, Button, Card, Field, Input, Select, Spinner } from '../../components/ui'
import { api } from '../../lib/api'
import { useRealtime } from '../../lib/RealtimeContext'
import useFetch from '../../lib/useFetch'
import useTitle from '../../lib/useTitle'

export default function AdminPricing() {
  useTitle('Admin · Dynamic Pricing')
  const { tick, toast, refresh } = useRealtime()
  const { data: configs, loading, error } = useFetch('/api/admin/pricing/config', tick)
  const { data: overrides } = useFetch('/api/admin/pricing/overrides', tick)

  const [editing, setEditing] = useState({})
  const [busyKey, setBusyKey] = useState('')
  const [ovForm, setOvForm] = useState({
    name: 'Eid Peak Demand',
    scope: 'eid_date',
    corridor_origin: '',
    corridor_dest: '',
    delta: '0.35',
    starts_at: '',
    ends_at: '',
  })
  const [ovBusy, setOvBusy] = useState(false)

  const list = Array.isArray(configs) ? configs : (configs?.items || configs?.fare_configs || [])
  const ovList = Array.isArray(overrides) ? overrides : (overrides?.items || [])

  const saveConfig = async (cfg) => {
    const draft = editing[cfg.category || cfg.key] || cfg
    setBusyKey(cfg.category || cfg.key)
    try {
      await api('/api/admin/pricing/config', {
        method: 'PUT',
        body: {
          category: cfg.category || cfg.key,
          fare_min: Number(draft.fare_min),
          fare_max: Number(draft.fare_max),
          rent_min: Number(draft.rent_min),
          rent_max: Number(draft.rent_max),
          commission_pct: Number(draft.commission_pct ?? 10),
          surge_cap_normal: Number(draft.surge_cap_normal ?? 1.75),
          surge_cap_eid: Number(draft.surge_cap_eid ?? 2.25),
        },
      })
      toast(`Updated rate card for ${cfg.category || cfg.key}`, 'ok')
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setBusyKey('')
    }
  }

  const addOverride = async (e) => {
    e.preventDefault()
    setOvBusy(true)
    try {
      await api('/api/admin/pricing/overrides', {
        method: 'POST',
        body: {
          name: ovForm.name.trim(),
          scope: ovForm.scope,
          corridor_origin: ovForm.scope === 'corridor' ? (ovForm.corridor_origin.trim() || null) : null,
          corridor_dest: ovForm.scope === 'corridor' ? (ovForm.corridor_dest.trim() || null) : null,
          delta: Number(ovForm.delta),
          starts_at: ovForm.starts_at ? new Date(ovForm.starts_at).toISOString() : null,
          ends_at: ovForm.ends_at ? new Date(ovForm.ends_at).toISOString() : null,
          is_active: true,
        },
      })
      toast('Pricing override added', 'ok')
      refresh()
    } catch (err) {
      toast(err.message, 'error')
    } finally {
      setOvBusy(false)
    }
  }

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-extrabold tracking-tight text-moss-950">Pricing, Commission & Eid Overrides</h1>
        <p className="text-sm text-moss-600">Manage DB-backed rate cards, platform commission %, surge caps (1.75× normal / 2.25× Eid), and seasonal overrides.</p>
      </div>

      {loading && !configs && <Spinner />}
      {error && <Alert>{error}</Alert>}

      <div className="grid gap-4 md:grid-cols-2">
        {list.map((c) => {
          const key = c.category || c.key
          const val = editing[key] || c
          const setField = (f) => (e) => setEditing((prev) => ({ ...prev, [key]: { ...val, [f]: e.target.value } }))
          return (
            <Card key={key} className="p-5 space-y-3">
              <div className="flex items-center justify-between">
                <h2 className="text-base font-extrabold capitalize text-moss-950">{c.label || key.replace('_', ' ')}</h2>
                <Badge tone="moss">{val.commission_pct ?? 10}% comm</Badge>
              </div>
              <div className="grid grid-cols-2 gap-2.5">
                <Field label="Min ৳/km"><Input type="number" value={val.fare_min ?? ''} onChange={setField('fare_min')} /></Field>
                <Field label="Max ৳/km"><Input type="number" value={val.fare_max ?? ''} onChange={setField('fare_max')} /></Field>
                <Field label="Rent Min ৳/d"><Input type="number" value={val.rent_min ?? ''} onChange={setField('rent_min')} /></Field>
                <Field label="Rent Max ৳/d"><Input type="number" value={val.rent_max ?? ''} onChange={setField('rent_max')} /></Field>
                <Field label="Commission %"><Input type="number" step="0.5" value={val.commission_pct ?? 10} onChange={setField('commission_pct')} /></Field>
                <Field label="Normal Cap ×"><Input type="number" step="0.05" value={val.surge_cap_normal ?? 1.75} onChange={setField('surge_cap_normal')} /></Field>
              </div>
              <Button className="w-full py-2 text-xs" disabled={busyKey === key} onClick={() => saveConfig(c)}>
                {busyKey === key ? 'Saving...' : 'Save Rate Card'}
              </Button>
            </Card>
          )
        })}
      </div>

      {/* BD Holiday / Eid Peak Demand Overrides */}
      <Card className="p-5 sm:p-6">
        <h2 className="text-lg font-extrabold text-moss-950">BD Holiday / Eid Peak Demand Overrides</h2>
        <form onSubmit={addOverride} className="mt-4 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
          <Field label="Label"><Input required value={ovForm.name} onChange={(e) => setOvForm({ ...ovForm, name: e.target.value })} /></Field>
          <Field label="Scope">
            <Select value={ovForm.scope} onChange={(e) => setOvForm({ ...ovForm, scope: e.target.value })}>
              <option value="eid_date">Eid Peak Demand</option>
              <option value="nationwide">Nationwide</option>
              <option value="corridor">Specific Corridor</option>
            </Select>
          </Field>
          <Field label="Delta (-0.5 to +2.0)" hint="e.g. 0.35 = +35%, -0.10 = -10%">
            <Input required type="number" step="0.05" min="-0.5" max="2.0" value={ovForm.delta} onChange={(e) => setOvForm({ ...ovForm, delta: e.target.value })} />
          </Field>
          {ovForm.scope === 'corridor' && (
            <>
              <Field label="Origin Hub"><Input value={ovForm.corridor_origin} onChange={(e) => setOvForm({ ...ovForm, corridor_origin: e.target.value })} placeholder="Dhaka" /></Field>
              <Field label="Destination Hub"><Input value={ovForm.corridor_dest} onChange={(e) => setOvForm({ ...ovForm, corridor_dest: e.target.value })} placeholder="Chattogram" /></Field>
            </>
          )}
          <Field label="Starts"><Input type="datetime-local" value={ovForm.starts_at} onChange={(e) => setOvForm({ ...ovForm, starts_at: e.target.value })} /></Field>
          <Field label="Ends"><Input type="datetime-local" value={ovForm.ends_at} onChange={(e) => setOvForm({ ...ovForm, ends_at: e.target.value })} /></Field>
          <div className="sm:col-span-2 lg:col-span-3">
            <Button type="submit" disabled={ovBusy} className="px-5 py-2 text-xs">{ovBusy ? 'Adding...' : 'Add Seasonal Override'}</Button>
          </div>
        </form>

        {ovList.length > 0 && (
          <div className="mt-5 space-y-2 border-t border-moss-100 pt-4">
            {ovList.map((ov) => (
              <div key={ov.id} className="flex flex-wrap items-center justify-between gap-2 rounded-xl bg-moss-50 px-4 py-2.5 text-sm">
                <div>
                  <span className="font-bold text-moss-950">{ov.name}</span>
                  <span className="ml-2 text-xs text-moss-600">
                    ({ov.scope}{ov.corridor_origin && ov.corridor_dest ? `: ${ov.corridor_origin} → ${ov.corridor_dest}` : ''})
                  </span>
                </div>
                <Badge tone="sand">
                  {ov.delta != null ? `${ov.delta >= 0 ? '+' : ''}${Math.round(Number(ov.delta) * 100)}%` : `${Number(ov.multiplier || 1).toFixed(2)}×`}
                </Badge>
              </div>
            ))}
          </div>
        )}
      </Card>
    </div>
  )
}
