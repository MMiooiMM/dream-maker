import { BrowserRouter, Routes, Route } from 'react-router-dom'
import { lazy, Suspense } from 'react'
import ErrorBoundary from '@/components/ErrorBoundary'
import HomePage from '@/pages/HomePage'

const ProjectsPage = lazy(() => import('@/pages/ProjectsPage'))
const EditorPage = lazy(() => import('@/pages/EditorPage'))

function LoadingFallback() {
  return (
    <div className="flex items-center justify-center h-screen">
      <div className="text-center space-y-3">
        <div className="animate-spin inline-block w-8 h-8 border-4 border-primary border-t-transparent rounded-full" role="status" aria-label="載入中" />
        <p className="text-sm text-muted-foreground">載入中...</p>
      </div>
    </div>
  )
}

function App() {
  return (
    <ErrorBoundary>
      <BrowserRouter basename={import.meta.env.BASE_URL}>
        <Suspense fallback={<LoadingFallback />}>
          <Routes>
            <Route path="/" element={<HomePage />} />
            <Route path="/projects" element={<ProjectsPage />} />
            <Route path="/editor/:id" element={<EditorPage />} />
            <Route path="*" element={
              <div className="flex items-center justify-center h-screen">
                <div className="text-center space-y-3">
                  <p className="text-4xl">404</p>
                  <p className="text-muted-foreground">找不到此頁面</p>
                  <a href="/" className="text-primary hover:underline">回首頁</a>
                </div>
              </div>
            } />
          </Routes>
        </Suspense>
      </BrowserRouter>
    </ErrorBoundary>
  )
}

export default App
