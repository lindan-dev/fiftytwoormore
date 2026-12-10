export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "13.0.5"
  }
  public: {
    Tables: {
      activities: {
        Row: {
          activity_date: string
          created_at: string
          emoji: string | null
          id: string
          location_country: string | null
          location_label: string | null
          location_lat: number | null
          location_lng: number | null
          notes: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          activity_date?: string
          created_at?: string
          emoji?: string | null
          id?: string
          location_country?: string | null
          location_label?: string | null
          location_lat?: number | null
          location_lng?: number | null
          notes?: string | null
          user_id: string
        }
        Update: {
          activity_date?: string
          created_at?: string
          emoji?: string | null
          id?: string
          location_country?: string | null
          location_label?: string | null
          location_lat?: number | null
          location_lng?: number | null
          notes?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "activities_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      admin_alert_log: {
        Row: {
          alerted_at: string
          rule: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          alerted_at?: string
          rule: string
          user_id: string
        }
        Update: {
          alerted_at?: string
          rule?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "admin_alert_log_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      admin_audit_log: {
        Row: {
          action: string
          actor_user_id: string | null
          created_at: string
          details: NonNullable<Json>
          id: string
          target_user_id: string | null
        }
        ComputedFields: never
        Insert: {
          action: string
          actor_user_id?: string | null
          created_at?: string
          details?: NonNullable<Json>
          id?: string
          target_user_id?: string | null
        }
        Update: {
          action?: string
          actor_user_id?: string | null
          created_at?: string
          details?: NonNullable<Json>
          id?: string
          target_user_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "admin_audit_log_actor_user_id_fkey"
            columns: ["actor_user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      benchmark_cohorts: {
        Row: {
          cohort_key: string
          computed_at: string | null
          couple_count: number | null
          id: string
          median_consistency_score: number | null
          median_monthly_count: number | null
          median_rolling_4_weeks: number | null
          median_streak_length: number | null
          p25_monthly_count: number | null
          p75_monthly_count: number | null
          period: string
          period_type: string
        }
        ComputedFields: never
        Insert: {
          cohort_key: string
          computed_at?: string | null
          couple_count?: number | null
          id?: string
          median_consistency_score?: number | null
          median_monthly_count?: number | null
          median_rolling_4_weeks?: number | null
          median_streak_length?: number | null
          p25_monthly_count?: number | null
          p75_monthly_count?: number | null
          period: string
          period_type: string
        }
        Update: {
          cohort_key?: string
          computed_at?: string | null
          couple_count?: number | null
          id?: string
          median_consistency_score?: number | null
          median_monthly_count?: number | null
          median_rolling_4_weeks?: number | null
          median_streak_length?: number | null
          p25_monthly_count?: number | null
          p75_monthly_count?: number | null
          period?: string
          period_type?: string
        }
        Relationships: []
      }
      couple_invitations: {
        Row: {
          created_at: string
          id: string
          receiver_email: string
          sender_id: string
          status: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          id?: string
          receiver_email: string
          sender_id: string
          status?: string
        }
        Update: {
          created_at?: string
          id?: string
          receiver_email?: string
          sender_id?: string
          status?: string
        }
        Relationships: [
          {
            foreignKeyName: "couple_invitations_sender_id_fkey"
            columns: ["sender_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      couples: {
        Row: {
          anniversary: string | null
          created_at: string
          id: string
          user1_id: string
          user2_id: string
        }
        ComputedFields: never
        Insert: {
          anniversary?: string | null
          created_at?: string
          id?: string
          user1_id: string
          user2_id: string
        }
        Update: {
          anniversary?: string | null
          created_at?: string
          id?: string
          user1_id?: string
          user2_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "couples_user1_id_fkey"
            columns: ["user1_id"]
            isOneToOne: true
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
          {
            foreignKeyName: "couples_user2_id_fkey"
            columns: ["user2_id"]
            isOneToOne: true
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      email_digest_log: {
        Row: {
          created_at: string | null
          id: string
          message_id: string | null
          resend_message_id: string | null
          sent_at: string | null
          subject: string | null
          type: string
          user_id: string
          variant_key: string | null
          week_number: number
          year: number
        }
        ComputedFields: never
        Insert: {
          created_at?: string | null
          id?: string
          message_id?: string | null
          resend_message_id?: string | null
          sent_at?: string | null
          subject?: string | null
          type: string
          user_id: string
          variant_key?: string | null
          week_number: number
          year: number
        }
        Update: {
          created_at?: string | null
          id?: string
          message_id?: string | null
          resend_message_id?: string | null
          sent_at?: string | null
          subject?: string | null
          type?: string
          user_id?: string
          variant_key?: string | null
          week_number?: number
          year?: number
        }
        Relationships: [
          {
            foreignKeyName: "email_digest_log_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      email_events: {
        Row: {
          created_at: string
          event: string
          event_at: string
          id: string
          message_id: string
          metadata: Json | null
          type: string
          user_id: string
          variant_key: string | null
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          event: string
          event_at?: string
          id?: string
          message_id: string
          metadata?: Json | null
          type: string
          user_id: string
          variant_key?: string | null
        }
        Update: {
          created_at?: string
          event?: string
          event_at?: string
          id?: string
          message_id?: string
          metadata?: Json | null
          type?: string
          user_id?: string
          variant_key?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "email_events_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      feature_flags: {
        Row: {
          key: string
          mode: string
          updated_at: string
        }
        ComputedFields: never
        Insert: {
          key: string
          mode?: string
          updated_at?: string
        }
        Update: {
          key?: string
          mode?: string
          updated_at?: string
        }
        Relationships: []
      }
      planned_moments: {
        Row: {
          completed_at: string | null
          confirmed_at: string | null
          couple_id: string
          created_at: string
          id: string
          note: string | null
          owner_notified_at: string | null
          partner_notified_at: string | null
          planned_date: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          completed_at?: string | null
          confirmed_at?: string | null
          couple_id: string
          created_at?: string
          id?: string
          note?: string | null
          owner_notified_at?: string | null
          partner_notified_at?: string | null
          planned_date: string
          user_id: string
        }
        Update: {
          completed_at?: string | null
          confirmed_at?: string | null
          couple_id?: string
          created_at?: string
          id?: string
          note?: string | null
          owner_notified_at?: string | null
          partner_notified_at?: string | null
          planned_date?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "planned_moments_couple_id_fkey"
            columns: ["couple_id"]
            isOneToOne: false
            referencedRelation: "couples"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "planned_moments_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      profiles: {
        Row: {
          benchmark_opt_in: boolean | null
          beta_partner_name: string | null
          beta_signup_date: string | null
          birthday: string | null
          created_at: string
          email_digest_enabled: boolean | null
          id: string
          is_beta_user: boolean | null
          last_log_at: string | null
          name: string | null
          signup_at: string | null
          streak_weeks: number | null
          timezone: string | null
          updated_at: string
          user_id: string
          year_total: number | null
        }
        ComputedFields: never
        Insert: {
          benchmark_opt_in?: boolean | null
          beta_partner_name?: string | null
          beta_signup_date?: string | null
          birthday?: string | null
          created_at?: string
          email_digest_enabled?: boolean | null
          id?: string
          is_beta_user?: boolean | null
          last_log_at?: string | null
          name?: string | null
          signup_at?: string | null
          streak_weeks?: number | null
          timezone?: string | null
          updated_at?: string
          user_id: string
          year_total?: number | null
        }
        Update: {
          benchmark_opt_in?: boolean | null
          beta_partner_name?: string | null
          beta_signup_date?: string | null
          birthday?: string | null
          created_at?: string
          email_digest_enabled?: boolean | null
          id?: string
          is_beta_user?: boolean | null
          last_log_at?: string | null
          name?: string | null
          signup_at?: string | null
          streak_weeks?: number | null
          timezone?: string | null
          updated_at?: string
          user_id?: string
          year_total?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "profiles_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: true
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      prompt_answers: {
        Row: {
          answers: NonNullable<Json>
          created_at: string
          id: string
          partner_notified_at: string | null
          round_id: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          answers: NonNullable<Json>
          created_at?: string
          id?: string
          partner_notified_at?: string | null
          round_id: string
          updated_at?: string
          user_id: string
        }
        Update: {
          answers?: NonNullable<Json>
          created_at?: string
          id?: string
          partner_notified_at?: string | null
          round_id?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "prompt_answers_round_id_fkey"
            columns: ["round_id"]
            isOneToOne: false
            referencedRelation: "prompt_rounds"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "prompt_answers_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      prompt_rounds: {
        Row: {
          couple_id: string
          created_at: string
          id: string
          prompt_id: string
          week_start: string
        }
        ComputedFields: never
        Insert: {
          couple_id: string
          created_at?: string
          id?: string
          prompt_id: string
          week_start: string
        }
        Update: {
          couple_id?: string
          created_at?: string
          id?: string
          prompt_id?: string
          week_start?: string
        }
        Relationships: [
          {
            foreignKeyName: "prompt_rounds_couple_id_fkey"
            columns: ["couple_id"]
            isOneToOne: false
            referencedRelation: "couples"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "prompt_rounds_prompt_id_fkey"
            columns: ["prompt_id"]
            isOneToOne: false
            referencedRelation: "prompts"
            referencedColumns: ["id"]
          },
        ]
      }
      prompts: {
        Row: {
          active: boolean
          category: string
          created_at: string
          id: string
          sort_order: number
          text: string
        }
        ComputedFields: never
        Insert: {
          active?: boolean
          category: string
          created_at?: string
          id?: string
          sort_order: number
          text: string
        }
        Update: {
          active?: boolean
          category?: string
          created_at?: string
          id?: string
          sort_order?: number
          text?: string
        }
        Relationships: []
      }
      push_notification_log: {
        Row: {
          channel: string
          created_at: string
          delivery_scope: string
          id: string
          outcome: string | null
          reason: string | null
          type: string
          user_id: string
          week_number: number
          year: number
        }
        ComputedFields: never
        Insert: {
          channel: string
          created_at?: string
          delivery_scope?: string
          id?: string
          outcome?: string | null
          reason?: string | null
          type: string
          user_id: string
          week_number: number
          year: number
        }
        Update: {
          channel?: string
          created_at?: string
          delivery_scope?: string
          id?: string
          outcome?: string | null
          reason?: string | null
          type?: string
          user_id?: string
          week_number?: number
          year?: number
        }
        Relationships: [
          {
            foreignKeyName: "push_notification_log_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      push_tokens: {
        Row: {
          created_at: string
          device_type: string | null
          id: string
          token: string
          updated_at: string
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string
          device_type?: string | null
          id?: string
          token: string
          updated_at?: string
          user_id: string
        }
        Update: {
          created_at?: string
          device_type?: string | null
          id?: string
          token?: string
          updated_at?: string
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "push_tokens_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      superuser_last_check: {
        Row: {
          last_check_at: string | null
          updated_at: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          last_check_at?: string | null
          updated_at?: string | null
          user_id: string
        }
        Update: {
          last_check_at?: string | null
          updated_at?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "superuser_last_check_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: true
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      user_events: {
        Row: {
          created_at: string | null
          event_data: Json | null
          event_name: string
          id: string
          session_id: string | null
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string | null
          event_data?: Json | null
          event_name: string
          id?: string
          session_id?: string | null
          user_id: string
        }
        Update: {
          created_at?: string | null
          event_data?: Json | null
          event_name?: string
          id?: string
          session_id?: string | null
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "user_events_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      user_roles: {
        Row: {
          created_at: string | null
          id: string
          role: Database["public"]["Enums"]["app_role"]
          user_id: string
        }
        ComputedFields: never
        Insert: {
          created_at?: string | null
          id?: string
          role: Database["public"]["Enums"]["app_role"]
          user_id: string
        }
        Update: {
          created_at?: string | null
          id?: string
          role?: Database["public"]["Enums"]["app_role"]
          user_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "user_roles_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "user_funnel"
            referencedColumns: ["user_id"]
          },
        ]
      }
      yearly_review_sent: {
        Row: {
          sent_at: string
          user_id: string
          year: number
        }
        ComputedFields: never
        Insert: {
          sent_at?: string
          user_id: string
          year: number
        }
        Update: {
          sent_at?: string
          user_id?: string
          year?: number
        }
        Relationships: [
          {
            foreignKeyName: "yearly_review_sent_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["user_id"]
          },
        ]
      }
    }
    Views: {
      funnel_summary: {
        Row: {
          rank: number | null
          stage: string | null
          users: number | null
        }
        ComputedFields: never
        Relationships: []
      }
      stuck_users: {
        Row: {
          email: string | null
          name: string | null
          rule: string | null
          since: string | null
          user_id: string | null
        }
        ComputedFields: never
        Relationships: []
      }
      user_funnel: {
        Row: {
          active_week2: boolean | null
          activity_count: number | null
          connected_at: string | null
          created_at: string | null
          email: string | null
          email_confirmed_at: string | null
          first_activity_at: string | null
          has_push_token: boolean | null
          invite_created_at: string | null
          last_activity_at: string | null
          name: string | null
          onboarded_at: string | null
          stage: string | null
          stage_rank: number | null
          user_id: string | null
        }
        ComputedFields: never
        Relationships: []
      }
    }
    Functions: {
      admin_all_users: {
        Args: Record<PropertyKey, never>
        Returns: {
          created_at: string
          email: string
          email_confirmed_at: string
          is_superuser: boolean
          is_test: boolean
          last_sign_in_at: string
          name: string
          user_id: string
        }[]
      }
      admin_audit_recent: {
        Args: Record<PropertyKey, never>
        Returns: {
          action: string
          actor_email: string
          created_at: string
          details: Json
          target_user_id: string
        }[]
      }
      admin_beta_users: {
        Args: Record<PropertyKey, never>
        Returns: {
          created_at: string
          email: string
          is_beta: boolean
          is_superuser: boolean
          is_test: boolean
          name: string
          user_id: string
        }[]
      }
      admin_delete_preview: {
        Args: { _user_id: string }
        Returns: {
          created_at: string
          email: string
          invitations: number
          is_self: boolean
          is_superuser: boolean
          name: string
          own_activities: number
          own_planned_moments: number
          own_prompt_answers: number
          partner_activities: number
          partner_email: string
          partner_name: string
          partner_planned_moments: number
          partner_prompt_answers: number
          partner_user_id: string
          push_tokens: number
          user_id: string
        }[]
      }
      admin_flag_log_recent: {
        Args: Record<PropertyKey, never>
        Returns: {
          action: string
          actor_email: string
          created_at: string
          details: Json
          target_user_id: string
        }[]
      }
      admin_flags_list: {
        Args: Record<PropertyKey, never>
        Returns: {
          applies_to: number
          beta_members: number
          key: string
          mode: string
          updated_at: string
        }[]
      }
      admin_is_superuser: { Args: Record<PropertyKey, never>; Returns: boolean }
      admin_set_beta_user: {
        Args: { p_on: boolean; p_user_id: string }
        Returns: boolean
      }
      admin_set_flag: {
        Args: { p_key: string; p_mode: string }
        Returns: {
          changed: boolean
          key: string
          mode: string
          updated_at: string
        }[]
      }
      admin_stuck_users: {
        Args: Record<PropertyKey, never>
        Returns: {
          email: string | null
          name: string | null
          rule: string | null
          since: string | null
          user_id: string | null
        }[]
        SetofOptions: {
          from: "*"
          to: "stuck_users"
          isOneToOne: false
          isSetofReturn: true
        }
      }
      admin_user_funnel: {
        Args: Record<PropertyKey, never>
        Returns: {
          active_week2: boolean | null
          activity_count: number | null
          connected_at: string | null
          created_at: string | null
          email: string | null
          email_confirmed_at: string | null
          first_activity_at: string | null
          has_push_token: boolean | null
          invite_created_at: string | null
          last_activity_at: string | null
          name: string | null
          onboarded_at: string | null
          stage: string | null
          stage_rank: number | null
          user_id: string | null
        }[]
        SetofOptions: {
          from: "*"
          to: "user_funnel"
          isOneToOne: false
          isSetofReturn: true
        }
      }
      admin_weekly_metrics: {
        Args: { p_now?: string; p_weeks?: number }
        Returns: Json
      }
      check_moment_date: {
        Args: {
          p_couple_id: string
          p_date: string
          p_ignore_id: string
          p_user_id: string
        }
        Returns: undefined
      }
      complete_moment: { Args: { p_id: string }; Returns: Json }
      confirm_moment: { Args: { p_id: string }; Returns: Json }
      couple_today: { Args: { p_couple_id: string }; Returns: string }
      couple_week_start: { Args: { p_couple_id: string }; Returns: string }
      delete_past_moments: { Args: Record<PropertyKey, never>; Returns: number }
      feature_enabled: { Args: { flag_key: string }; Returns: boolean }
      feature_enabled_for: {
        Args: { flag_key: string; uid: string }
        Returns: boolean
      }
      get_partner_id: { Args: { user_id: string }; Returns: string }
      has_role: {
        Args: {
          _role: Database["public"]["Enums"]["app_role"]
          _user_id: string
        }
        Returns: boolean
      }
      i_have_answered: { Args: { p_round_id: string }; Returns: boolean }
      is_beta_user_or_partner: { Args: { _user_id: string }; Returns: boolean }
      moment_last_day: { Args: { p_today: string }; Returns: string }
      moment_open_count: {
        Args: {
          p_ignore_id: string
          p_today: string
          p_user_id: string
          p_week_start: string
        }
        Returns: number
      }
      moments_state: { Args: Record<PropertyKey, never>; Returns: Json }
      move_moment: { Args: { p_date: string; p_id: string }; Returns: Json }
      my_couple_id: { Args: Record<PropertyKey, never>; Returns: string }
      plan_moment: { Args: { p_date: string; p_note?: string }; Returns: Json }
      question_state: { Args: Record<PropertyKey, never>; Returns: Json }
      recent_signup_exists: { Args: { _email: string }; Returns: boolean }
      remove_moment: { Args: { p_id: string }; Returns: Json }
      round_is_mine: { Args: { p_round_id: string }; Returns: boolean }
      submit_answers: {
        Args: { p_answers: Json; p_round_id: string }
        Returns: Json
      }
    }
    Enums: {
      app_role: "superuser" | "user" | "beta_user" | "test_user"
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {
      app_role: ["superuser", "user", "beta_user", "test_user"],
    },
  },
} as const
