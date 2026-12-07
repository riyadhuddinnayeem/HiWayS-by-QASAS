import { Button, PageHeader } from '../components/ui'
import useTitle from '../lib/useTitle'

export default function NotFound() {
  useTitle('Page not found')
  return (
    <div className="pb-10 text-center">
      <PageHeader eyebrow="404" title="This road does not exist">The page you are looking for was moved or never existed.</PageHeader>
      <Button to="/">Back to home</Button>
    </div>
  )
}
