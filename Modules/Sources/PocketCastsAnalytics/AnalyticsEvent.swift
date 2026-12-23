import Foundation

public enum AnalyticsEvent: String, CaseIterable {
    // MARK: - App Lifecycle

    case applicationInstalled = "application_installed"
    case applicationOpened = "application_opened"
    case applicationUpdated = "application_updated"
    case applicationClosed = "application_closed"

    case appClipOpened = "app_clip_opened"

    // MARK: - User Lifecycle

    case userSignedIn = "user_signed_in"
    case userSignedOut = "user_signed_out"
    case userSignInFailed = "user_sign_in_failed"
    case userAccountCreated = "user_account_created"
    case userAccountCreationFailed = "user_account_creation_failed"
    case userAccountDeleted = "user_account_deleted"
    case userEmailUpdated = "user_email_updated"
    case userPasswordUpdated = "user_password_updated"
    case userPasswordReset = "user_password_reset"
    case ssoStarted = "sso_started"

    // MARK: - Payment Events

    case purchaseSuccessful = "purchase_successful"
    case purchaseFailed = "purchase_failed"
    case purchaseCancelled = "purchase_cancelled"

    // MARK: - Plus Upsell Dialog

    case plusPromotionShown = "plus_promotion_shown"
    case plusPromotionDismissed = "plus_promotion_dismissed"
    case plusPromotionUpgradeButtonTapped = "plus_promotion_upgrade_button_tapped"
    case plusPromotionNotNowButtonTapped = "plus_promotion_not_now_button_tapped"
    case plusPromotionSubscriptionTierChanged = "plus_promotion_subscription_tier_changed"
    case plusPromotionSubscriptionFrequencyChanged = "plus_promotion_subscription_frequency_changed"
    case plusPromotionPrivacyPolicyTapped = "plus_promotion_privacy_policy_tapped"
    case plusPromotionTermsAndConditionsTapped = "plus_promotion_terms_and_conditions_tapped"
    case plusPromotionDetailsTapped = "plus_promotion_details_tapped"
    case plusPromotionBannerButtonTapped = "plus_promotion_banner_button_tapped"

    // MARK: - Setup Account

    case setupAccountShown = "setup_account_shown"
    case setupAccountDismissed = "setup_account_dismissed"
    case setupAccountButtonTapped = "setup_account_button_tapped"

    // MARK: - Onboarding

    case onboardingCarouselShown = "onboarding_carousel_shown"
    case onboardingGetStarted = "onboarding_get_started"

    // MARK: - Sign in View

    case signInShown = "sign_in_shown"
    case signInDismissed = "sign_in_dismissed"
    case signInTypeTapped = "sign_in_type_tapped" // tvOS: switching between QR code and password sign-in
    case signInSyncShown = "sign_in_sync_shown" // tvOS: sync of user data

    // MARK: - Create Account

    case createAccountShown = "create_account_shown"
    case createAccountDismissed = "create_account_dismissed"
    case createAccountNextButtonTapped = "create_account_next_button_tapped"

    // MARK: - Select Payment Frequency

    case selectPaymentFrequencyShown = "select_payment_frequency_shown"
    case selectPaymentFrequencyDismissed = "select_payment_frequency_dismissed"
    case selectPaymentFrequencyNextButtonTapped = "select_payment_frequency_next_button_tapped"

    // MARK: - Podcasts List

    case podcastsListShown = "podcasts_list_shown"
    case podcastsListFolderButtonTapped = "podcasts_list_folder_button_tapped"
    case podcastsListPodcastTapped = "podcasts_list_podcast_tapped"
    case podcastsListFolderTapped = "podcasts_list_folder_tapped"
    case podcastsListOptionsButtonTapped = "podcasts_list_options_button_tapped"
    case podcastsListReordered = "podcasts_list_reordered"
    case podcastsListModalOptionTapped = "podcasts_list_modal_option_tapped"
    case podcastsListSortOrderChanged = "podcasts_list_sort_order_changed"
    case podcastsListLayoutChanged = "podcasts_list_layout_changed"
    case podcastsListBadgesChanged = "podcasts_list_badges_changed"
    case podcastsListPlayedPodcastsChanged = "podcasts_list_played_podcasts_changed"
    case podcastsListDiscoverButtonTapped = "podcasts_list_discover_button_tapped"
    case podcastsListNotificationsTapped = "podcasts_list_notifications_tapped"

    // MARK: - Newsletter Opt In

    case newsletterOptInChanged = "newsletter_opt_in_changed"

    // MARK: - Forgot Password

    case forgotPasswordShown = "forgot_password_shown"
    case forgotPasswordDismissed = "forgot_password_dismissed"

    // MARK: - Account Updated View

    case accountUpdatedShown = "account_updated_shown"
    case accountUpdatedDismissed = "account_updated_dismissed"

    // MARK: - Table Swipe Actions for Podcast episodes

    case episodeSwipeActionPerformed = "episode_swipe_action_performed"

    // MARK: - Profile View

    case profileShown = "profile_shown"
    case profileSettingsButtonTapped = "profile_settings_button_tapped"
    case profileAccountButtonTapped = "profile_account_button_tapped"
    case profileRefreshButtonTapped = "profile_refresh_button_tapped"
    case profileBookmarksShow = "profile_bookmarks_show"

    case accountDetailsCancelTapped = "account_details_cancel_tapped"
    case accountDetailsShowTOS = "account_details_show_tos"
    case accountDetailsShowPrivacyPolicy = "account_details_show_privacy_policy"
    case accountDetailsChangeAvatar = "account_details_change_avatar"
    case accountDetailsSubscription = "account_details_subscription"

    // MARK: - Upgrade banner

    case upgradeBannerDismissed = "upgrade_banner_dismissed"

    // MARK: - Stats View

    case statsShown = "stats_shown"
    case statsDismissed = "stats_dismissed"
    case heatmapInfoOpened = "heatmap_info_opened"

    // MARK: - Folders

    case folderShown = "folder_shown"
    case folderCreateShown = "folder_create_shown"
    case folderPodcastPickerSearchPerformed = "folder_podcast_picker_search_performed"
    case folderPodcastPickerSearchCleared = "folder_podcast_picker_search_cleared"
    case folderPodcastPickerFilterChanged = "folder_podcast_picker_filter_changed"
    case folderCreateNameShown = "folder_create_name_shown"
    case folderCreateColorShown = "folder_create_color_shown"
    case folderSaved = "folder_saved"
    case folderChoosePodcastsShown = "folder_choose_podcasts_shown"
    case folderChoosePodcastsDismissed = "folder_choose_podcasts_dismissed"
    case folderAddPodcastsButtonTapped = "folder_add_podcasts_button_tapped"
    case folderOptionsButtonTapped = "folder_options_button_tapped"
    case folderSortByChanged = "folder_sort_by_changed"
    case folderOptionsModalOptionTapped = "folder_options_modal_option_tapped"
    case folderEditShown = "folder_edit_shown"
    case folderEditDismissed = "folder_edit_dismissed"
    case folderEditDeleteButtonTapped = "folder_edit_delete_button_tapped"
    case folderDeleted = "folder_deleted"
    case folderChooseShown = "folder_choose_shown"
    case folderChooseFolderTapped = "folder_choose_folder_tapped"
    case folderChooseRemovedFromFolder = "folder_choose_removed_from_folder"
    case folderPodcastModalOptionTapped = "folder_podcast_modal_option_tapped"

    case suggestedFoldersPageShown = "suggested_folders_page_shown"
    case suggestedFoldersPageDismissed = "suggested_folders_page_dismissed"
    case suggestedFoldersUseSuggestedFoldersTapped = "suggested_folders_use_suggested_folders_tapped"
    case suggestedFoldersCreateCustomFolderTapped = "suggested_folders_create_custom_folder_tapped"
    case suggestedFoldersPreviewFolderTapped = "suggested_folders_preview_folder_tapped"
    case suggestedFoldersReplaceFoldersTapped = "suggested_folders_replace_folders_tapped"
    case suggestedFoldersReplaceFoldersConfirmTapped = "suggested_folders_replace_folders_confirm_tapped"

    // MARK: - Tab Bar Items

    case podcastsTabOpened = "podcasts_tab_opened"
    case filtersTabOpened = "filters_tab_opened"
    case discoverTabOpened = "discover_tab_opened"
    case profileTabOpened = "profile_tab_opened"
    case upNextTabOpened = "up_next_tab_opened"

    // MARK: - Downloads View

    case downloadsShown = "downloads_shown"
    case downloadsOptionsButtonTapped = "downloads_options_button_tapped"
    case downloadsOptionsModalOptionTapped = "downloads_options_modal_option_tapped"
    case freeUpSpaceBannerShown = "free_up_space_banner_shown"
    case freeUpSpaceManageDownloadsTapped = "free_up_space_manage_downloads_tapped"
    case freeUpSpaceModalShown = "free_up_space_modal_shown"
    case freeUpSpaceMaybeLaterTapped = "free_up_space_maybe_later_tapped"

    case downloadsMultiSelectEntered = "downloads_multi_select_entered"
    case downloadsSelectAllButtonTapped = "downloads_select_all_button_tapped"
    case downloadsMultiSelectExited = "downloads_multi_select_exited"

    // MARK: - Downloads Clean Up View

    case downloadsCleanUpShown = "downloads_clean_up_shown"
    case downloadsCleanUpButtonTapped = "downloads_clean_up_button_tapped"
    case downloadsCleanUpCompleted = "downloads_clean_up_completed"

    // MARK: - Listening History

    case listeningHistoryShown = "listening_history_shown"
    case listeningHistoryOptionsButtonTapped = "listening_history_options_button_tapped"
    case listeningHistoryOptionsModalOptionTapped = "listening_history_options_modal_option_tapped"

    case listeningHistoryMultiSelectEntered = "listening_history_multi_select_entered"
    case listeningHistorySelectAllButtonTapped = "listening_history_select_all_button_tapped"
    case listeningHistoryMultiSelectExited = "listening_history_multi_select_exited"

    case listeningHistoryCleared = "listening_history_cleared"
    case listeningHistoryClearConfirmationShown = "listening_history_clear_confirmation_shown"
    case listeningHistoryClearConfirmationDismissed = "listening_history_clear_confirmation_dismissed"

    case listeningHistoryDiscoverButtonTapped = "listening_history_discover_button_tapped"

    // MARK: - Uploaded Files

    case uploadedFilesShown = "uploaded_files_shown"
    case uploadedFilesOptionsButtonTapped = "uploaded_files_options_button_tapped"
    case uploadedFilesOptionsModalOptionTapped = "uploaded_files_options_modal_option_tapped"
    case uploadedFilesAddButtonTapped = "uploaded_files_add_button_tapped"

    case uploadedFilesMultiSelectEntered = "uploaded_files_multi_select_entered"
    case uploadedFilesSelectAllButtonTapped = "uploaded_files_select_all_button_tapped"
    case uploadedFilesMultiSelectExited = "uploaded_files_multi_select_exited"

    case uploadedFilesSortByChanged = "uploaded_files_sort_by_changed"
    case uploadedFilesHelpButtonTapped = "uploaded_files_help_button_tapped"

    // MARK: - User File Details View

    case userFileDeleted = "user_file_deleted"
    case userFileDetailShown = "user_file_detail_shown"
    case userFileDetailDismissed = "user_file_detail_dismissed"
    case userFileDetailOptionTapped = "user_file_detail_option_tapped"
    case userFileEditShown = "user_file_edit_shown"
    case userFileEditDismissed = "user_file_edit_dismissed"
    case userFileEditSave = "user_file_edit_save"
    case userFileDeleteShown = "user_file_delete_shown"
    case userFileDeleteDismissed = "user_file_delete_dismissed"

    case userFilePlayPauseButtonTapped = "user_file_play_pause_button_tapped"

    // MARK: - Starred

    case starredShown = "starred_shown"
    case starredMultiSelectEntered = "starred_multi_select_entered"
    case starredSelectAllButtonTapped = "starred_select_all_button_tapped"
    case starredMultiSelectExited = "starred_multi_select_exited"

    // MARK: - Playback

    case playbackPlay = "playback_play"
    case playbackPause = "playback_pause"
    case playbackSkipBack = "playback_skip_back"
    case playbackSkipForward = "playback_skip_forward"
    case playbackSeek = "playback_seek"

    case playbackEffectSettingsViewAppeared = "playback_effect_settings_view_appeared"
    case playbackEffectSettingsChanged = "playback_effect_settings_changed"
    case playbackEffectSpeedChanged = "playback_effect_speed_changed"
    case playbackEffectTrimSilenceToggled = "playback_effect_trim_silence_toggled"
    case playbackEffectTrimSilenceAmountChanged = "playback_effect_trim_silence_amount_changed"
    case playbackEffectVolumeBoostToggled = "playback_effect_volume_boost_toggled"

    case playbackChapterSkipped = "playback_chapter_skipped"

    case playbackFailed = "playback_failed"
    case playbackErrorShown = "playback_error_shown"
    case playbackErrorTapped = "playback_error_tapped"

    /// Emitted once playback actually starts, reporting the protocol the source resolved to
    /// (`hls`/`progressive`). Gated behind `FeatureFlag.hls`.
    case playbackSourceResolved = "playback_source_resolved"

    /// Emitted when the user toggles an HLS video stream between video and audio-only rendering.
    /// Gated behind `FeatureFlag.hls`.
    case playbackHlsToggled = "playback_hls_toggled"

    // MARK: - Autoplay
    case playbackEpisodeAutoplayed = "playback_episode_autoplayed"
    case autoplayStarted = "autoplay_started"
    case autoplayFinishedLastEpisode = "autoplay_finished_last_episode"

    // MARK: - Filters

    case filterListShown = "filter_list_shown"
    case filterListReordered = "filter_list_reordered"

    case filterCreateButtonTapped = "filter_create_button_tapped"

    case filterDeleted = "filter_deleted"
    case filterUpdated = "filter_updated"
    case filterCreated = "filter_created"
    case filterCreateShown = "filter_create_shown"
    case filterCreateAsManualPlaylistTapped = "filter_create_as_manual_playlist_tapped"
    case filterCreateAsSmartPlaylistTapped = "filter_create_as_smart_playlist_tapped"
    case filterCreateCancelled = "filter_create_cancelled"
    case filterDeleteTriggered = "filter_delete_triggered"
    case filterDeleteDismissed = "filter_delete_dismissed"

    case filterShown = "filter_shown"
    case filterTooltipShown = "filter_tooltip_shown"
    case filterTooltipClosed = "filter_tooltip_closed"

    case filterMultiSelectEntered = "filter_multi_select_entered"
    case filterSelectAll = "filter_select_all"
    case filterDeselectAll = "filter_deselect_all"
    case filterSelectAllAbove = "filter_select_all_above"
    case filterSelectAllBelow = "filter_select_all_below"
    case filterDeselectAllAbove = "filter_deselect_all_above"
    case filterDeselectAllBelow = "filter_deselect_all_below"
    case filterMultiSelectExited = "filter_multi_select_exited"

    case filterOptionsButtonTapped = "filter_options_button_tapped"
    case filterSortByChanged = "filter_sort_by_changed"
    case filterEditDismissed = "filter_edit_dismissed"

    case filterSiriShortcutsShown = "filter_siri_shortcuts_shown"
    case filterSiriShortcutAdded = "filter_siri_shortcut_added"
    case filterSiriShortcutRemoved = "filter_siri_shortcut_removed"

    case filterAutoDownloadUpdated = "filter_auto_download_updated"
    case filterAutoDownloadLimitUpdated = "filter_auto_download_limit_updated"

    case filterAddEpisodesShown = "filter_add_episodes_shown"
    case filterAddEpisodesFolderTapped = "filter_add_episodes_folder_tapped"
    case filterAddEpisodesPodcastTapped = "filter_add_episodes_podcast_tapped"
    case filterAddEpisodesEpisodeTapped = "filter_add_episodes_episode_tapped"

    case filterEditRulesTapped = "filter_edit_rules_tapped"
    case filterAddEpisodesTapped = "filter_add_episodes_tapped"

    case filterPlayAllTapped = "filter_play_all_tapped"
    case filterPlayAllReplaceAndPlayTapped = "filter_play_all_replace_and_play_tapped"
    case filterPlayAllDismissed = "filter_play_all_dismissed"

    case filterOptionsTapped = "filter_options_tapped"
    case filterSelectEpisodesTapped = "filter_select_episodes_tapped"
    case filterSortByTapped = "filter_sort_by_tapped"
    case filterDownloadAllTapped = "filter_download_all_tapped"
    case filterChromeCastTapped = "filter_chrome_cast_tapped"
    case filterArchiveAllTapped = "filter_archive_all_tapped"
    case filterUnarchiveAllTapped = "filter_unarchive_all_tapped"
    case filterRearrangeEpisodesTapped = "filter_rearrange_episodes_tapped"

    case filterShowArchivedTapped = "filter_show_archived_tapped"
    case filterHideArchivedTapped = "filter_hide_archived_tapped"

    case filterRemoveFromPlaylistTapped = "filter_remove_from_playlist_tapped"

    case filterNameUpdated = "filter_name_updated"

    case filterEditRulesCtaEmptyTapped = "filter_edit_rules_cta_empty_tapped"
    case filterAddEpisodesCtaEmptyTapped = "filter_add_episodes_cta_empty_tapped"
    case filterBrowseShowsCtaEmptyTapped = "filter_browse_shows_cta_empty_tapped"
    case filterShowArchivedCtaEmptyTapped = "filter_show_archived_cta_empty_tapped"

    case filterManualEpisodesRearranged = "filter_manual_episodes_rearranged"
    case filterManualEpisodeDeleted = "filter_manual_episode_deleted"

    case episodeRecentlyPlayedSortOptionTooltipShown = "episode_recently_played_sort_option_tooltip_shown"
    case episodeRecentlyPlayedSortOptionTooltipDismissed = "episode_recently_played_sort_option_tooltip_dismissed"

    case upNextSortTooltipShown = "up_next_sort_tooltip_shown"
    case upNextSortTooltipClosed = "up_next_sort_tooltip_closed"

    case episodeAddedToList = "episode_added_to_list"
    case episodeRemovedFromList = "episode_removed_from_list"

    case addToPlaylistsShown = "add_to_playlists_shown"
    case addToPlaylistsEpisodeAddTapped = "add_to_playlists_episode_add_tapped"
    case addToPlaylistsRemoveTapped = "add_to_playlists_remove_tapped"
    case addToPlaylistsNewPlaylistTapped = "add_to_playlists_new_playlist_tapped"
    case addToPlaylistsCreateNewPlaylistTapped = "add_to_playlists_create_new_playlist_tapped"

    // MARK: - Podcast screen

    case podcastScreenShown = "podcast_screen_shown"
    case podcastScreenFolderTapped = "podcast_screen_folder_tapped"
    case podcastScreenSettingsTapped = "podcast_screen_settings_tapped"
    case podcastScreenFundingTapped = "podcast_screen_funding_tapped"
    case podcastScreenSubscribeTapped = "podcast_screen_subscribe_tapped"
    case podcastScreenUnsubscribeTapped = "podcast_screen_unsubscribe_tapped"
    case podcastScreenSearchPerformed = "podcast_screen_search_performed"
    case podcastScreenSearchCleared = "podcast_screen_search_cleared"
    case podcastScreenOptionsTapped = "podcast_screen_options_tapped"
    case podcastScreenToggleArchived = "podcast_screen_toggle_archived"
    case podcastScreenShareTapped = "podcast_screen_share_tapped"
    case podcastScreenToggleSummary = "podcast_screen_toggle_summary"
    case podcastScreenPodcastDescriptionTapped = "podcast_screen_podcast_description_tapped"
    case podcastsScreenSortOrderChanged = "podcasts_screen_sort_order_changed"
    case podcastsScreenEpisodeGroupingChanged = "podcasts_screen_episode_grouping_changed"
    case podcastsScreenTabTapped = "podcasts_screen_tab_tapped"
    case podcastScreenPodcastDescriptionLinkTapped = "podcast_screen_podcast_description_link_tapped"
    case podcastScreenNotificationsTapped = "podcast_screen_notifications_tapped"
    case podcastScreenPodcastDetailsLinkTapped = "podcast_screen_podcast_details_link_tapped"
    case podcastScreenCategoryTapped = "podcast_screen_category_tapped"
    case podcastScreenNetworkTapped = "podcast_screen_network_tapped"
    case podcastScreenYouMightLikeTapped = "podcast_screen_you_might_like_tapped"
    case podcastScreenYouMightLikeSubscribed = "podcast_screen_you_might_like_subscribed"
    case podcastScreenSeasonOptionsTapped = "podcast_screen_season_options_tapped"
    case podcastScreenSeasonOptionsSelectAllTapped = "podcast_screen_season_options_select_all_tapped"
    case podcastScreenSeasonOptionsDownloadAllTapped = "podcast_screen_season_options_download_all_tapped"
    case podcastScreenSeasonOptionsRemoveAllTapped = "podcast_screen_season_options_remove_all_tapped"
    case podcastScreenSeasonOptionsArchiveAllTapped = "podcast_screen_season_options_archive_all_tapped"
    case podcastScreenSeasonOptionsUnarchiveAllTapped = "podcast_screen_season_options_unarchive_all_tapped"

    // MARK: - App Store Review Request

    case appStoreReviewRequested = "app_store_review_requested"
    case rateUsTapped = "rate_us_tapped"

    // MARK: - Signed out alert

    case signedOutAlertShown = "signed_out_alert_shown"

    // MARK: - Discover

    case homeShown = "home_shown" // tvOS Home tab
    case discoverShown = "discover_shown"
    case discoverCategoryShown = "discover_category_shown"
    case discoverCategoriesPillTapped = "discover_categories_pill_tapped"
    case discoverFeaturedPodcastTapped = "discover_featured_podcast_tapped"
    case discoverFeaturedPodcastSubscribed = "discover_featured_podcast_subscribed"
    case discoverShowAllTapped = "discover_show_all_tapped"
    case discoverCategoryCloseButtonTapped = "discover_category_close_button_tapped"
    case discoverCategoriesPickerPick = "discover_categories_picker_pick"
    case discoverCategoriesPickerClosed = "discover_categories_picker_closed"
    case discoverCategoriesPickerShown = "discover_categories_picker_shown"

    case discoverListImpression = "discover_list_impression"
    case discoverListShowAllTapped = "discover_list_show_all_tapped"
    case discoverListEpisodeTapped = "discover_list_episode_tapped"
    case discoverListEpisodePlay = "discover_list_episode_play"
    case discoverListPodcastTapped = "discover_list_podcast_tapped"
    case discoverListPodcastSubscribed = "discover_list_podcast_subscribed"
    case discoverListShareTapped = "discover_list_share_tapped"

    case discoverFeaturedPageChanged = "discover_featured_page_changed"
    case discoverSmallListPageChanged = "discover_small_list_page_changed"
    case discoverLargeListPageChanged = "discover_large_list_page_changed"

    case discoverRegionChanged = "discover_region_changed"
    case discoverCollectionLinkTapped = "discover_collection_link_tapped"

    case discoverAdCategoryTapped = "discover_ad_category_tapped"
    case discoverAdCategorySubscribed = "discover_ad_category_subscribed"

    // MARK: - Mini Player

    case miniPlayerLongPressMenuShown = "mini_player_long_press_menu_shown"
    case miniPlayerLongPressMenuOptionTapped = "mini_player_long_press_menu_option_tapped"
    case miniPlayerLongPressMenuDismissed = "mini_player_long_press_menu_dismissed"

    // MARK: - Up Next

    case upNextShown = "up_next_shown"
    case upNextQueueCleared = "up_next_queue_cleared"
    case upNextNowPlayingTapped = "up_next_now_playing_tapped"
    case upNextQueueEpisodeTapped = "up_next_queue_episode_tapped"
    case upNextQueueEpisodeLongPressed = "up_next_queue_episode_long_pressed"
    case upNextMultiSelectEntered = "up_next_multi_select_entered"
    case upNextSelectAllButtonTapped = "up_next_select_all_button_tapped"
    case upNextMultiSelectExited = "up_next_multi_select_exited"
    case upNextQueueReordered = "up_next_queue_reordered"
    case upNextQueueEpisodeDraggedToPlay = "up_next_queue_episode_dragged_to_play"
    case upNextDismissed = "up_next_dismissed"
    case upNextShuffleEnabled = "up_next_shuffle_enabled"
    case upNextSort = "up_next_sort"
    case upNextDiscoverButtonTapped = "up_next_discover_button_tapped"

    // MARK: - Privacy

    case privacySettingsShown = "privacy_settings_shown"
    case analyticsOptIn = "analytics_opt_in"
    case analyticsOptOut = "analytics_opt_out"

    // MARK: - Player

    case playerShown = "player_shown"
    case playerDismissed = "player_dismissed"

    case playerTabSelected = "player_tab_selected"
    case playerShowNotesLinkTapped = "player_show_notes_link_tapped"
    case playerChapterSelected = "player_chapter_selected"
    case playerChapterFingerprintCalculated = "player_chapter_fingerprint_calculated"
    case playerPodcastNameTapped = "player_podcast_name_tapped"

    case playerPreviousChapterTapped = "player_previous_chapter_tapped"
    case playerNextChapterTapped = "player_next_chapter_tapped"
    case playerEpisodeCompleted = "player_episode_completed"


    // MARK: - Player: Sleep Timer

    case playerSleepTimerEnabled = "player_sleep_timer_enabled"
    case playerSleepTimerExtended = "player_sleep_timer_extended"
    case playerSleepTimerCancelled = "player_sleep_timer_cancelled"
    case playerSleepTimerRestarted = "player_sleep_timer_restarted"
    case playerSleepTimerSettingsTapped = "player_sleep_timer_settings_tapped"

    // MARK: - Player: Shelf

    case playerShelfActionTapped = "player_shelf_action_tapped"
    case playerShelfOverflowMenuShown = "player_shelf_overflow_menu_shown"
    case playerShelfOverflowMenuRearrangeStarted = "player_shelf_overflow_menu_rearrange_started"
    case playerShelfOverflowMenuRearrangeActionMoved = "player_shelf_overflow_menu_rearrange_action_moved"
    case playerShelfOverflowMenuRearrangeFinished = "player_shelf_overflow_menu_rearrange_finished"

    // MARK: - Episode Events

    case episodeStarred = "episode_starred"
    case episodeBulkStarred = "episode_bulk_starred"

    case episodeUnstarred = "episode_unstarred"
    case episodeBulkUnstarred = "episode_bulk_unstarred"

    case episodeDownloadQueued = "episode_download_queued"
    case episodeDownloadFinished = "episode_download_finished"
    case episodeBulkDownloadQueued = "episode_bulk_download_queued"
    case episodeDownloadCancelled = "episode_download_cancelled"
    case episodeDownloadFailed = "episode_download_failed"
    case episodeDownloadsStale = "episode_downloads_stale"
    case episodeDownloadTasks = "episode_download_tasks"

    case episodeUploadQueued = "episode_upload_queued"
    case episodeUploadFinished = "episode_upload_finished"
    case episodeUploadFailed = "episode_upload_failed"
    case episodeUploadCancelled = "episode_upload_cancelled"
    case episodeDeletedFromCloud = "episode_deleted_from_cloud"

    case episodeDownloadDeleted = "episode_download_deleted"
    case episodeBulkDownloadDeleted = "episode_bulk_download_deleted"

    case episodeArchived = "episode_archived"
    case episodeBulkArchived = "episode_bulk_archived"

    case episodeUnarchived = "episode_unarchived"
    case episodeBulkUnarchived = "episode_bulk_unarchived"

    case episodeMarkedAsPlayed = "episode_marked_as_played"
    case episodeBulkMarkedAsPlayed = "episode_bulk_marked_as_played"

    case episodeMarkedAsUnplayed = "episode_marked_as_unplayed"
    case episodeBulkMarkedAsUnplayed = "episode_bulk_marked_as_unplayed"

    case episodeAddedToUpNext = "episode_added_to_up_next"
    case episodeBulkAddToUpNext = "episode_bulk_add_to_up_next"

    case episodeRemovedFromUpNext = "episode_removed_from_up_next"

    case episodeRemovedListeningHistory = "episode_removed_listening_history"

    case podcastShared = "podcast_shared"

    // MARK: - Episode Detail

    case episodeDetailShown = "episode_detail_shown"
    case episodeDetailShowNotesLinkTapped = "episode_detail_show_notes_link_tapped"
    case episodeDetailShowNotesTimestampTapped = "episode_detail_show_notes_timestamp_tapped"
    case episodeDetailPodcastNameTapped = "episode_detail_podcast_name_tapped"
    case episodeDetailDismissed = "episode_detail_dismissed"
    case episodeDetailTabChanged = "episode_detail_tab_changed"
    case episodeActionsShown = "episode_actions_shown"

    // MARK: - Multi Select View

    case multiSelectViewOverflowMenuShown = "multi_select_view_overflow_menu_shown"
    case multiSelectViewOverflowMenuRearrangeStarted = "multi_select_view_overflow_menu_rearrange_started"
    case multiSelectViewOverflowMenuRearrangeActionMoved = "multi_select_view_overflow_menu_rearrange_action_moved"
    case multiSelectViewOverflowMenuRearrangeFinished = "multi_select_view_overflow_menu_rearrange_finished"

    // MARK: - Pull to Refresh

    case pulledToRefresh = "pulled_to_refresh"

    // MARK: - Push notifications

    case notificationsOptInShown = "notifications_opt_in_shown"
    case notificationsOptInAllowed = "notifications_opt_in_allowed"
    case notificationsOptInDenied = "notifications_opt_in_denied"

    case notificationsPermissionsShown = "notifications_permissions_shown"
    case notificationsPermissionsAllowTapped = "notifications_permissions_allow_tapped"
    case notificationsPermissionsOpenSystemSettings = "notifications_permissions_open_system_settings"

    case notificationOpened = "notification_opened"

    // MARK: - Podcast Settings

    case podcastSettingsFeedErrorTapped = "podcast_settings_feed_error_tapped"
    case podcastSettingsFeedErrorUpdateTapped = "podcast_settings_feed_error_update_tapped"
    case podcastSettingsFeedErrorFixSucceeded = "podcast_settings_feed_error_fix_succeeded"
    case podcastSettingsFeedErrorFixFailed = "podcast_settings_feed_error_fix_failed"

    case podcastSettingsAutoDownloadToggled = "podcast_settings_auto_download_toggled"
    case podcastSettingsNotificationsToggled = "podcast_settings_notifications_toggled"
    case podcastSettingsAutoAddUpNextToggled = "podcast_settings_auto_add_up_next_toggled"
    case podcastSettingsAutoAddUpNextPositionOptionChanged = "podcast_settings_auto_add_up_next_position_option_changed"

    case podcastSettingsCustomPlaybackEffectsToggled = "podcast_settings_custom_playback_effects_toggled"

    case podcastSettingsSkipFirstChanged = "podcast_settings_skip_first_changed"
    case podcastSettingsSkipLastChanged = "podcast_settings_skip_last_changed"

    case podcastSettingsAutoArchiveToggled = "podcast_settings_auto_archive_toggled"
    case podcastSettingsAutoArchivePlayedChanged = "podcast_settings_auto_archive_played_changed"
    case podcastSettingsAutoArchiveInactiveChanged = "podcast_settings_auto_archive_inactive_changed"
    case podcastSettingsAutoArchiveEpisodeLimitChanged = "podcast_settings_auto_archive_episode_limit_changed"

    case podcastSettingsSiriShortcutAdded = "podcast_settings_siri_shortcut_added"
    case podcastSettingsSiriShortcutRemoved = "podcast_settings_siri_shortcut_removed"

    // MARK: - Settings: General

    case settingsGeneralShown = "settings_general_shown"
    case settingsGeneralRowActionChanged = "settings_general_row_action_changed"
    case settingsGeneralEpisodeGroupingChanged = "settings_general_episode_grouping_changed"
    case settingsGeneralEpisodeGroupingApplyToExisting = "settings_general_episode_grouping_apply_to_existing"
    case settingsGeneralEpisodeGroupingDoNotApplyToExisting = "settings_general_episode_grouping_do_not_apply_to_existing"
    case settingsGeneralArchivedEpisodesChanged = "settings_general_archived_episodes_changed"
    case settingsGeneralArchivedEpisodesApplyToExisting = "settings_general_archived_episodes_apply_to_existing"
    case settingsGeneralArchivedEpisodesDoNotApplyToExisting = "settings_general_archived_episodes_do_not_apply_to_existing"
    case settingsGeneralUpNextSwipeChanged = "settings_general_up_next_swipe_changed"
    case settingsGeneralOpenLinksInBrowserToggled = "settings_general_open_links_in_browser_toggled"
    case settingsGeneralSkipForwardChanged = "settings_general_skip_forward_changed"
    case settingsGeneralSkipBackChanged = "settings_general_skip_back_changed"
    case settingsGeneralKeepScreenAwakeToggled = "settings_general_keep_screen_awake_toggled"
    case settingsGeneralOpenPlayerAutomaticallyToggled = "settings_general_open_player_automatically_toggled"
    case settingsGeneralDisableLockScreenScrubberToggled = "settings_general_disable_lock_screen_scrubber_toggled"
    case settingsGeneralIntelligentPlaybackToggled = "settings_general_intelligent_playback_toggled"
    case settingsGeneralPlayUpNextOnTapToggled = "settings_general_play_up_next_on_tap_toggled"
    case settingsGeneralAudioOnlyToggled = "settings_general_audio_only_toggled"
    case settingsGeneralExtraPlaybackActionsToggled = "settings_general_extra_playback_actions_toggled"
    case settingsGeneralLegacyBluetoothToggled = "settings_general_legacy_bluetooth_toggled"
    case settingsGeneralMultiSelectGestureToggled = "settings_general_multi_select_gesture_toggled"
    case settingsGeneralPublishChapterTitlesToggled = "settings_general_publish_chapter_titles_toggled"
    case settingsGeneralGeneratedChaptersToggled = "settings_general_generated_chapters_toggled"
    case settingsGeneralWhatsNewUnreadDotToggled = "settings_general_whats_new_unread_dot_toggled"
    case settingsGeneralAutoplayToggled = "settings_general_autoplay_toggled"
    case settingsGeneralAutoSleepTimerRestartToggled = "settings_general_auto_sleep_timer_restart_toggled"
    case settingsGeneralShakeToResetSleepTimerToggled = "settings_general_shake_to_reset_sleep_timer_toggled"

    // MARK: - Settings: Notifications

    case settingsNotificationsShown = "settings_notifications_shown"
    case settingsNotificationsNewEpisodesToggled = "settings_notifications_new_episodes_toggled"
    case settingsNotificationsPodcastsChanged = "settings_notifications_podcasts_changed"
    case settingsNotificationsAppBadgeChanged = "settings_notifications_app_badge_changed"
    case settingsNotificationsTrendingToggle = "settings_notifications_trending_toggle"
    case settingsNotificationsDailyRemindersToggle = "settings_notifications_daily_reminders_toggle"
    case settingsNotificationsNewFeaturesToggle = "settings_notifications_new_features_toggle"
    case settingsNotificationsOffersToggle = "settings_notifications_offers_toggle"

    // MARK: - Settings: Appearance

    case settingsAppearanceShown = "settings_appearance_shown"
    case settingsAppearanceFollowSystemThemeToggled = "settings_appearance_follow_system_theme_toggled"
    case settingsAppearanceThemeChanged = "settings_appearance_theme_changed"
    case settingsAppearanceLightThemeChanged = "settings_appearance_light_theme_changed"
    case settingsAppearanceDarkThemeChanged = "settings_appearance_dark_theme_changed"
    case settingsAppearanceAppIconChanged = "settings_appearance_app_icon_changed"
    case settingsAppearanceRefreshAllArtworkTapped = "settings_appearance_refresh_all_artwork_tapped"
    case settingsAppearanceUseEmbeddedArtworkToggled = "settings_appearance_use_embedded_artwork_toggled"
    case settingsAppearanceUseDarkUpNextToggled = "settings_appearance_use_dark_up_next_toggled"
    case settingsAppearanceTabBarMinimizingToggled = "settings_appearance_tab_bar_minimizing_toggled"

    // MARK: - Settings: Auto Archive

    case settingsAutoArchiveShown = "settings_auto_archive_shown"
    case settingsAutoArchivePlayedChanged = "settings_auto_archive_played_changed"
    case settingsAutoArchiveInactiveChanged = "settings_auto_archive_inactive_changed"
    case settingsAutoArchiveIncludeStarredToggled = "settings_auto_archive_include_starred_toggled"

    // MARK: - Settings: Auto Download

    case settingsAutoDownloadShown = "settings_auto_download_shown"
    case settingsAutoDownloadUpNextToggled = "settings_auto_download_up_next_toggled"
    case settingsAutoDownloadNewEpisodesToggled = "settings_auto_download_new_episodes_toggled"
    case settingsAutoDownloadOnFollowPodcastToggled = "settings_auto_download_on_follow_podcast_toggled"
    case settingsAutoDownloadLimitDownloadsChanged = "settings_auto_download_limit_downloads_changed"
    case settingsAutoDownloadPodcastsChanged = "settings_auto_download_podcasts_changed"
    case settingsAutoDownloadFiltersChanged = "settings_auto_download_filters_changed"
    case settingsAutoDownloadOnlyOnWifiToggled = "settings_auto_download_only_on_wifi_toggled"

    // MARK: - Settings: Auto Add to Up Next

    case settingsAutoAddUpNextShown = "settings_auto_add_up_next_shown"
    case settingsAutoAddUpNextAutoAddLimitChanged = "settings_auto_add_up_next_auto_add_limit_changed"
    case settingsAutoAddUpNextLimitReachedChanged = "settings_auto_add_up_next_limit_reached_changed"
    case settingsAutoAddUpNextPodcastsChanged = "settings_auto_add_up_next_podcasts_changed"
    case settingsAutoAddUpNextPodcastPositionOptionChanged = "settings_auto_add_up_next_podcast_position_option_changed"

    // MARK: - Settings: Storage & Data Use

    case settingsStorageShown = "settings_storage_shown"
    case settingsStorageWarnBeforeUsingDataToggled = "settings_storage_warn_before_using_data_toggled"

    // MARK: - Settings: Siri Shortcuts

    case settingsSiriShown = "settings_siri_shown"
    case settingsSiriShortcutAdded = "settings_siri_shortcut_added"
    case settingsSiriShortcutRemoved = "settings_siri_shortcut_removed"

    // MARK: - Settings: Apple Watch

    case settingsAppleWatchShown = "settings_apple_watch_shown"
    case settingsAppleWatchAutoDownloadUpNextToggled = "settings_apple_watch_auto_download_up_next_toggled"
    case settingsAppleWatchAutoDownloadEpisodesChanged = "settings_apple_watch_auto_download_episodes_changed"
    case settingsAppleWatchAutoDownloadDeleteDownloadsToggled = "settings_apple_watch_auto_download_delete_downloads_toggled"

    // MARK: - Settings: Files

    case settingsFilesShown = "settings_files_shown"
    case settingsFilesAutoAddUpNextToggled = "settings_files_auto_add_up_next_toggled"
    case settingsFilesDeleteLocalFileAfterPlayingToggled = "settings_files_delete_local_file_after_playing_toggled"
    case settingsFilesDeleteCloudFileAfterPlayingToggled = "settings_files_delete_cloud_file_after_playing_toggled"
    case settingsFilesAutoUploadToCloudToggled = "settings_files_auto_upload_to_cloud_toggled"
    case settingsFilesAutoDownloadFromCloudToggled = "settings_files_auto_download_from_cloud_toggled"
    case settingsFilesOnlyOnWifiToggled = "settings_files_only_on_wifi_toggled"

    // MARK: - Settings: Help and Feedback

    case settingsHelpShown = "settings_help_shown"
    case settingsGetSupport = "settings_get_support"
    case settingsLeaveFeedback = "settings_leave_feedback"
    case exportDatabaseTapped = "export_database_tapped"

    // MARK: - Settings: Troubleshooting

    case troubleshootingOrphanedEpisodesRemoveConfirmed = "troubleshooting_orphaned_episodes_remove_confirmed"
    case troubleshootingOrphanedEpisodesRemoved = "troubleshooting_orphaned_episodes_removed"

    // MARK: - Settings: Import / Export OPML

    case settingsImportShown = "settings_import_shown"
    case settingsImportExportTapped = "settings_import_export_tapped"
    case settingsImportExportStarted = "settings_import_export_started"
    case settingsImportExportFinished = "settings_import_export_finished"
    case settingsImportExportFailed = "settings_import_export_failed"

    // MARK: - Settings: About

    case settingsAboutShown = "settings_about_shown"
    case settingsAboutShareWithFriendsTapped = "settings_about_share_with_friends_tapped"
    case settingsAboutWebsiteTapped = "settings_about_website_tapped"
    case settingsAboutInstagramTapped = "settings_about_instagram_tapped"
    case settingsAboutTwitterTapped = "settings_about_twitter_tapped"
    case settingsAboutBlueskyTapped = "settings_about_bluesky_tapped"
    case settingsAboutAutomatticFamilyTapped = "settings_about_automattic_family_tapped"
    case settingsAboutLegalAndMoreTapped = "settings_about_legal_and_more_tapped"
    case settingsAboutWorkWithUsTapped = "settings_about_work_with_us_tapped"

    // MARK: - OPML Import

    case opmlImportStarted = "opml_import_started"
    case opmlImportFailed = "opml_import_failed"
    case opmlImportFinished = "opml_import_finished"

    // MARK: - Subscribe / Unsubscribe

    case podcastSubscribed = "podcast_subscribed"
    case podcastUnsubscribed = "podcast_unsubscribed"

    // MARK: - Podcast Search

    case searchShown = "search_shown"
    case searchDismissed = "search_dismissed"
    case searchPerformed = "search_performed"
    case searchFailed = "search_failed"
    case searchEmptyResults = "search_empty_results"
    case searchPredictiveFailed = "search_predictive_failed"
    case searchResultTapped = "search_result_tapped"
    case searchListShown = "search_list_shown"
    case searchCleared = "search_cleared"
    case searchFilterTapped = "search_filter_tapped"
    case searchPredictiveShown = "search_predictive_shown"
    case searchPredictiveTermTapped = "search_predictive_term_tapped"
    case searchPredictiveViewAllTapped = "search_predictive_view_all_tapped"

    // MARK: - Chromecast

    case chromecastViewShown = "chromecast_view_shown"
    case chromecastStartedCasting = "chromecast_started_casting"
    case chromecastStoppedCasting = "chromecast_stopped_casting"
    case chromecastViewDismissed = "chromecast_view_dismissed"

    // MARK: - Podcast List Share

    case sharePodcastsShown = "share_podcasts_shown"
    case sharePodcastsPodcastsSelected = "share_podcasts_podcasts_selected"
    case sharePodcastsListPublishStarted = "share_podcasts_list_publish_started"
    case sharePodcastsListPublishSucceeded = "share_podcasts_list_publish_succeeded"
    case sharePodcastsListPublishFailed = "share_podcasts_list_publish_failed"

    // MARK: - Incoming Share List

    case incomingShareListShown = "incoming_share_list_shown"
    case incomingShareListSubscribedAll = "incoming_share_list_subscribed_all"

    // MARK: - End of Year stats

    case endOfYearModalShown = "end_of_year_modal_shown"
    case endOfYearStoriesShown = "end_of_year_stories_shown"
    case endOfYearStoriesDismissed = "end_of_year_stories_dismissed"
    case endOfYearStoriesFailedToLoad = "end_of_year_stories_failed_to_load"
    case endOfYearStoryReplayButtonTapped = "end_of_year_story_replay_button_tapped"
    case endOfYearStoryShown = "end_of_year_story_shown"
    case endOfYearStoryShare = "end_of_year_story_share"
    case endOfYearStoryShared = "end_of_year_story_shared"
    case playbackShared = "playback_shared"
    case endOfYearProfileCardTapped = "end_of_year_profile_card_tapped"
    case endOfYearUpsellShown = "end_of_year_upsell_shown"
    case endOfYearLearnRatingsShown = "end_of_year_learn_ratings_shown"
    case endOfYearProfileCardShown = "end_of_year_profile_card_shown"
    case endOfYearModalTapped = "end_of_year_modal_tapped"
    case endOfYearModalDismissed = "end_of_year_modal_dismissed"
    case endOfYearPlusContinued = "end_of_year_plus_continued"
    case endOfYearQuizRevealed = "end_of_year_quiz_revealed"
    case endOfYearArchetypeAssigned = "end_of_year_archetype_assigned"

    // MARK: - Welcome View

    case welcomeShown = "welcome_shown"
    case welcomeDismissed = "welcome_dismissed"

    // MARK: - Import

    case onboardingImportShown = "onboarding_import_shown"
    case onboardingImportAppSelected = "onboarding_import_app_selected"
    case onboardingImportOpenAppTapped = "onboarding_import_open_app_tapped"
    case onboardingImportDismissed = "onboarding_import_dismissed"

    // MARK: - Recommendations

    case recommendationsShown = "recommendations_shown"
    case recommendationsDismissed = "recommendations_dismissed"
    case recommendationsSearchTapped = "recommendations_search_tapped"
    case recommendationsMoreTapped = "recommendations_more_tapped"
    case recommendationsContinueTapped = "recommendations_continue_tapped"
    case recommendationsImportTapped = "recommendations_import_tapped"

    // MARK: - Interests
    case onboardingInterestsShown = "onboarding_interests_shown"
    case onboardingInterestsNotNowTapped = "onboarding_interests_not_now_tapped"
    case onboardingInterestsCategorySelected = "onboarding_interests_category_selected"
    case onboardingInterestsShownMoreTapped = "onboarding_interests_shown_more_tapped"
    case onboardingInterestsContinueTapped = "onboarding_interests_continue_tapped"

    // MARK: - Cancel
    case cancelConfirmationViewShown = "cancel_confirmation_view_shown"
    case cancelConfirmationViewDismissed = "cancel_confirmation_view_dismissed"
    case cancelConfirmationStayButtonTapped = "cancel_confirmation_stay_button_tapped"
    case cancelConfirmationCancelButtonTapped = "cancel_confirmation_cancel_button_tapped"

    // MARK: - Search History
    case searchHistoryCleared = "search_history_cleared"
    case searchHistoryItemTapped = "search_history_item_tapped"
    case searchHistoryItemDeleteButtonTapped = "search_history_item_delete_button_tapped"

    // MARK: - Ratings
    case ratingStarsTapped = "rating_stars_tapped"
    case ratingScreenShown = "rating_screen_shown"
    case ratingScreenDismissed = "rating_screen_dismissed"
    case ratingScreenSubmitTapped = "rating_screen_submit_tapped"
    case notAllowedToRateScreenShown = "not_allowed_to_rate_screen_shown"
    case notAllowedToRateScreenDismissed = "not_allowed_to_rate_screen_dismissed"

    // MARK: - Patron
    case patronWelcomeAppIconChanged = "patron_welcome_app_icon_changed"

    // MARK: - What's New
    case whatsnewShown = "whatsnew_shown"
    case whatsnewDismissed = "whatsnew_dismissed"
    case whatsnewConfirmButtonTapped = "whatsnew_confirm_button_tapped"

    // MARK: - What's New Feed

    case whatsNewFeedShown = "whats_new_feed_shown"
    case whatsNewMessageShown = "whats_new_message_shown"
    case whatsNewActionTapped = "whats_new_action_tapped"
    case whatsNewReadAllTapped = "whats_new_read_all_tapped"

    /// The first answer an account gives a research poll, which is where its results are counted.
    case whatsNewPollResponseSubmitted = "whats_new_poll_response_submitted"

    // MARK: - Bookmarks
    case bookmarkCreated = "bookmark_created"
    case bookmarkUpdateTitle = "bookmark_update_title"
    case bookmarksGetBookmarksButtonTapped = "bookmarks_get_bookmarks_button_tapped"
    case bookmarksEmptyGoToHeadphoneSettings = "bookmarks_empty_go_to_headphone_settings"
    case bookmarkPlayTapped = "bookmark_play_tapped"
    case bookmarksSortByChanged = "bookmarks_sort_by_changed"
    case bookmarkDeleted = "bookmark_deleted"
    case bookmarkShareTapped = "bookmark_share_tapped"
    case bookmarkEditFormShown = "bookmark_edit_form_shown"
    case bookmarkEditFormDismissed = "bookmark_edit_form_dismissed"
    case bookmarkEditFormSubmitted = "bookmark_edit_form_submitted"
    case bookmarkDeleteFormShown = "bookmark_delete_form_shown"
    case bookmarkDeleteFormDismissed = "bookmark_delete_form_dismissed"
    case bookmarkDeleteFormSubmitted = "bookmark_delete_form_submitted"
    case bookmarkDetailsShown = "bookmark_details_shown"

    // MARK: - Smart Bookmarks
    case bookmarkTitleGenerated = "bookmark_title_generated"
    case bookmarkTitleGenerationFailed = "bookmark_title_generation_failed"
    case bookmarkTitleSuggestionTapped = "bookmark_title_suggestion_tapped"
    case bookmarkPassageEditorShown = "bookmark_passage_editor_shown"
    case bookmarkPassageEditorDismissed = "bookmark_passage_editor_dismissed"

    // MARK: - Headphone Controls
    case settingsHeadphoneControlsShown = "settings_headphone_controls_shown"
    case settingsHeadphoneControlsNextChanged = "settings_headphone_controls_next_changed"
    case settingsHeadphoneControlsPreviousChanged = "settings_headphone_controls_previous_changed"
    case settingsHeadphoneControlsBookmarkSoundToggled = "settings_headphone_controls_bookmark_sound_toggled"

    // MARK: - Skipping Chapters
    case chaptersShown = "chapters_shown"
    case chapterLinkClicked = "chapter_link_clicked"
    case deselectChaptersToggledOn = "deselect_chapters_toggled_on"
    case deselectChaptersToggledOff = "deselect_chapters_toggled_off"
    case deselectChaptersChapterSelected = "deselect_chapters_chapter_selected"
    case deselectChaptersChapterDeselected = "deselect_chapters_chapter_deselected"

    // MARK: - Kids Profile
    case kidsProfileBannerSeen = "kids_profile_banner_seen"
    case kidsProfileEarlyAccessRequested = "kids_profile_early_access_requested"
    case kidsProfileBannerDismissed = "kids_profile_banner_dismissed"
    case kidsProfileSendFeedbackTapped = "kids_profile_send_feedback_tapped"
    case kidsProfileNoThankYouTapped = "kids_profile_no_thank_you_tapped"
    case kidsProfileThankYouForYourInterestSeen = "kids_profile_thank_you_for_your_interest_seen"
    case kidsProfileFeedbackFormSeen = "kids_profile_feedback_form_seen"
    case kidsProfileFeedbackSent = "kids_profile_feedback_sent"

    // MARK: - Transcript

    case transcriptShown = "transcript_shown"
    case transcriptError = "transcript_error"
    case transcriptDismissed = "transcript_dismissed"
    case transcriptSearchShown = "transcript_search_shown"
    case transcriptSearchNextResult = "transcript_search_next_result"
    case transcriptSearchPreviousResult = "transcript_search_previous_result"
    case transcriptGeneratedPaywallShown = "transcript_generated_paywall_shown"
    case transcriptGeneratedPaywallDismissed = "transcript_generated_paywall_dismissed"
    case transcriptGeneratedPaywallSubscribeTapped = "transcript_generated_paywall_subscribe_tapped"
    case episodeDetailTranscriptCardShown = "episode_detail_transcript_card_shown"
    case episodeDetailTranscriptCardTapped = "episode_detail_transcript_card_tapped"
    case episodeTranscriptShown = "episode_transcript_shown"
    case transcriptShared = "transcript_shared"
    case transcriptTextHighlighted = "transcript_text_highlighted"
    case syncedTranscriptsSeekUsed = "synced_transcripts_seek_used"
    case syncedTranscriptsPreparationStarted = "synced_transcripts_preparation_started"
    case syncedTranscriptsPreparationCompleted = "synced_transcripts_preparation_completed"
    case syncedTranscriptsPreparationFailed = "synced_transcripts_preparation_failed"
    case syncedTranscriptsUnavailable = "synced_transcripts_unavailable"
    case syncedTranscriptsSeekFailed = "synced_transcripts_seek_failed"
    case syncedTranscriptsAutoScrollResumed = "synced_transcripts_auto_scroll_resumed"

    // MARK: - Widgets

    case widgetInstalled = "widget_installed"
    case widgetUninstalled = "widget_uninstalled"
    case widgetInteraction = "widget_interaction"

    // MARK: - Share Screen
    case shareScreenShown = "share_screen_shown"
    case shareScreenPlayTapped = "share_screen_play_tapped"
    case shareScreenPauseTapped = "share_screen_pause_tapped"
    case shareScreenClipShared = "share_screen_clip_shared"
    case shareScreenNavigationButtonTapped = "share_screen_navigation_button_tapped"
    case shareScreenEditButtonTapped = "share_screen_edit_button_tapped"
    case shareScreenCloseButtonTapped = "share_screen_close_button_tapped"

    // MARK: - Referrals

    case referralShareScreenShown = "referral_share_screen_shown"
    case referralShareScreenDismissed = "referral_share_screen_dismissed"
    case referralPassShared = "referral_pass_shared"
    case referralClaimScreenShown = "referral_claim_screen_shown"
    case referralActivateTapped = "referral_activate_tapped"
    case referralNotNowTapped = "referral_not_now_tapped"
    case referralUsedScreenShown = "referral_used_screen_shown"
    case referralPassBannerShown = "referral_pass_banner_shown"
    case referralPurchaseShown = "referral_purchase_shown"
    case referralPurchaseSuccess = "referral_purchase_success"
    case referralPassBannerHideTapped = "referral_pass_banner_hide_tapped"

    // MARK: - Winback
    case winbackScreenShown = "winback_screen_shown"
    case winbackScreenDismissed = "winback_screen_dismissed"
    case winbackContinueButtonTap = "winback_continue_button_tap"
    case winbackMainScreenRowTap = "winback_main_screen_row_tap"
    case winbackOfferClaimedDoneButtonTapped = "winback_offer_claimed_done_button_tapped"
    case winbackAvailablePlansBackButtonTapped = "winback_available_plans_back_button_tapped"
    case winbackCancelConfirmationStayButtonTapped = "winback_cancel_confirmation_stay_button_tapped"
    case winbackCancelConfirmationCancelButtonTapped = "winback_cancel_confirmation_cancel_button_tapped"
    case winbackAvailablePlansSelectPlan = "winback_available_plans_select_plan"
    case winbackAvailablePlansNewPlanPurchaseSuccessful = "winback_available_plans_new_plan_purchase_successful"
    case winbackWinbackOfferCancelButtonTapped = "winback_winback_offer_cancel_button_tapped"

    // MARK: - Cancel Subscription Survey
    case cancelSubscriptionSurveyShown = "cancel_subscription_survey_shown"
    case cancelSubscriptionSurveyDismissed = "cancel_subscription_survey_dismissed"
    case cancelSubscriptionSurveySubmitButtonTapped = "cancel_subscription_survey_submit_button_tapped"
    case cancelSubscriptionSurveyFeedbackSubmitSuccess = "cancel_subscription_survey_feedback_submit_success"
    case cancelSubscriptionSurveyFeedbackSubmitError = "cancel_subscription_survey_feedback_submit_error"

    // MARK: - Champion Dialog
    case pocketCastsChampionDialogShown = "pocket_casts_champion_dialog_shown"
    case pocketCastsChampionDialogRateButtonTapped = "pocket_casts_champion_dialog_rate_button_tapped"

    // MARK: - User Satisfaction Survey
    case userSatisfactionSurveyShown = "user_satisfaction_survey_shown"
    case userSatisfactionSurveyDismissed = "user_satisfaction_survey_dismissed"
    case userSatisfactionSurveyYesResponse = "user_satisfaction_survey_yes_response"
    case userSatisfactionSurveyNoResponse = "user_satisfaction_survey_no_response"

    // MARK: - Select/Choose Podcasts
    case settingsSelectPodcastsShown = "settings_select_podcasts_shown"
    case settingsSelectPodcastsDismissed = "settings_select_podcasts_dismissed"
    case settingsSelectPodcastsSelectAllTapped = "settings_select_podcasts_select_all_tapped"
    case settingsSelectPodcastsSelectNoneTapped = "settings_select_podcasts_select_none_tapped"
    case settingsSelectPodcastsPodcastToggled = "settings_select_podcasts_podcast_toggled"
    case settingsSelectPodcastsSelectAllPodcastsToggled = "settings_select_podcasts_select_all_podcasts_toggled"

    // MARK: - Podcast Feed Reload
    case podcastScreenRefreshEpisodeList = "podcast_screen_refresh_episode_list"
    case podcastScreenRefreshNoEpisodesFound = "podcast_screen_refresh_no_episodes_found"
    case podcastScreenRefreshNewEpisodeFound = "podcast_screen_refresh_new_episode_found"
    case podcastRefreshEpisodeTooltipShown = "podcast_refresh_episode_tooltip_shown"
    case podcastRefreshEpisodeTooltipDismissed = "podcast_refresh_episode_tooltip_dismissed"

    // MARK: - Encourage Account Creation
    case informationalModalViewShowed = "informational_modal_view_showed"
    case informationalModalViewDismissed = "informational_modal_view_dismissed"
    case informationalModalViewGetStartedTap = "informational_modal_view_get_started_tap"
    case informationalModalViewLoginTap = "informational_modal_view_login_tap"
    case informationalModalViewCardShowed = "informational_modal_view_card_showed"
    case informationalBannerViewDismissed = "informational_banner_view_dismissed"
    case informationalBannerViewCreateAccountTap = "informational_banner_view_create_account_tap"

    // MARK: - Podroll Information Modal
    case podcastScreenPodrollInformationModelShown = "podcast_screen_podroll_information_model_shown"
    case podcastScreenPodrollPodcastSubscribed = "podcast_screen_podroll_podcast_subscribed"
    case podcastScreenPodrollPodcastTapped = "podcast_screen_podroll_podcast_tapped"

    // MARK: - Banner Ads
    case bannerAdImpression = "banner_ad_impression"
    case bannerAdTapped = "banner_ad_tapped"
    case bannerAdReport = "banner_ad_report"

    // MARK: - Device Approval

    case deviceApproveShown = "device_approve_shown"
    case deviceApproveConnectTapped = "device_approve_connect_tapped"
    case deviceApproveDismissed = "device_approve_dismissed"
    case deviceSetupAccountTapped = "device_setup_account_tapped"
    case deviceApproveSuccessful = "device_approve_successful"
    case deviceApproveFailed = "device_approve_failed"

    // MARK: TV

    case browseNoAccountTapped = "browse_no_account_tapped"
    case bannerRowTapped = "banner_row_tapped"
}
