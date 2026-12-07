'use client';

import { AppProvider, type CustomMiniLogoProps } from '@wayvo-ai/core/ui/providers';
import { ccIsSidebarItemActive } from '@wayvo-ai/core/ui/navigation';
import { FeedbackProvider } from '@wayvo-ai/core/ui/feedback';
import { usePathname } from 'next/navigation';
import { useSidebarActions } from '@/components/sidebar/actions';
import {
  APP_NAME,
  APP_DESCRIPTION,
  DISABLE_HEADER_FILTERS_DEFAULT,
  IGNORE_CASE_DEFAULT,
  TEST_PASSWORD,
} from '@/lib/common/ui-constants';
import { cn } from '@/lib/utils';
import { AppSidebarContent } from '@/components/sidebar/app-sidebar-content';
import { DEFAULT_FEEDBACK_CONFIG } from '@wayvo-ai/core/common';
import { APP_VERSION } from '@/lib/app-info';

// Exol brand icon: yellow rounded square with the robot "X" face painted black
// on top (solid, not a cutout) so the X reads correctly on any background — the
// dark sidebar as well as the white application-switcher dropdown.
const CustomMiniLogo = ({ className }: CustomMiniLogoProps) => (
  <svg
    xmlns="http://www.w3.org/2000/svg"
    viewBox="0 0 33 33"
    aria-hidden="true"
    className={cn(className, 'size-6 shrink-0')}
  >
    <path
      fill="#fff200"
      d="M24.7949 0C29.249 0.000111294 32.8584 3.61035 32.8584 8.06445V24.7949C32.8583 29.2489 29.2489 32.8583 24.7949 32.8584H8.06445C3.61035 32.8584 0.000111297 29.249 0 24.7949V8.06445C0 3.61028 3.61028 0 8.06445 0H24.7949Z"
    />
    <path
      fill="#000000"
      d="M16.4434 16.8213C14.7468 16.8213 13.3401 17.3806 12.2227 18.498L6.35547 24.3652L9.24316 27.2529L15.0244 21.416C15.3908 21.0496 15.8537 20.8672 16.4131 20.8672C16.9724 20.8673 17.4441 21.0606 17.8301 21.4453L23.6172 27.2314L26.5078 24.3408H26.5059L20.6631 18.498C19.5457 17.3808 18.1383 16.8214 16.4434 16.8213ZM17.8125 11.3525C17.4475 11.7188 16.9841 11.9014 16.4248 11.9014C15.8654 11.9014 15.3939 11.708 15.0078 11.3232L9.31152 5.62695L6.41992 8.51855L12.1719 14.2705C13.2893 15.3878 14.6972 15.9473 16.3936 15.9473C18.0898 15.9472 19.4959 15.3877 20.6133 14.2705L26.3906 8.49414L23.5039 5.60742L17.8125 11.3525Z"
    />
  </svg>
);

// The header logo's target: the app's landing page (src/app/(secure)/(app)/home).
const homeHref = () => '/home';

// The floating assistant launcher's hover label.
const PAGE_ASSISTANT_OPTIONS = { launcherLabel: 'Ask AI' };

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  const pathname = usePathname();
  const hideSidebar = pathname === '/onboard';
  const executeSidebarAction = useSidebarActions();

  return (
    <FeedbackProvider
      config={{
        recording: { ...DEFAULT_FEEDBACK_CONFIG.recording, enabled: true },
        context: { appVersion: APP_VERSION },
      }}
    >
      <AppProvider
        hideSidebar={hideSidebar}
        executeSidebarAction={executeSidebarAction}
        isSidebarItemActive={ccIsSidebarItemActive}
        dynamicSidebarContent={AppSidebarContent}
        APP_NAME={APP_NAME}
        APP_DESCRIPTION={APP_DESCRIPTION}
        DISABLE_HEADER_FILTERS_DEFAULT={DISABLE_HEADER_FILTERS_DEFAULT}
        DEFAULT_ENABLE_NATURAL_LANGUAGE_SEARCH={true}
        DEFAULT_SEARCH_INPUT_MODE="nl"
        IGNORE_CASE_DEFAULT={IGNORE_CASE_DEFAULT}
        TEST_PASSWORD={TEST_PASSWORD}
        customMiniLogo={CustomMiniLogo}
        pageAssistant={PAGE_ASSISTANT_OPTIONS}
        homeHref={homeHref}
      >
        {children}
      </AppProvider>
    </FeedbackProvider>
  );
}
