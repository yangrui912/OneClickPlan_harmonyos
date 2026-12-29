import preferences from '@ohos.data.preferences'
import { Context } from '@ohos.abilityAccessCtrl'
import { TodoItem, FragmentStats, HabitStats, FragmentConfig, Medal } from '../common/Types'

// 新增：文件读写所需的模块
import { fileIo as fs, ReadOptions } from '@kit.CoreFileKit'
import { buffer } from '@kit.ArkTS'
import { common } from '@kit.AbilityKit'

// 用户交互数据类
class UserInteractionData {
  likes: number = 0
  favorites: number = 0
  coins: number = 0
  isLiked: boolean = false
  isFavorited: boolean = false
  addedToCalendar: boolean = false
}

// 用户偏好数据类（用于存储）
export class UserPreferencesData {
  timePreference: string = ''
  intensityLevel: string = ''
  focusAreas: string[] = []
  lastUpdated: string = ''
}

// 数据持久化管理类
export class StorageManager {
  private static instance: StorageManager
  private preferencesStore: preferences.Preferences | null = null
  private readonly STORE_NAME = 'user_interaction_data'
  // 新增：记录应用私有文件目录
  private filesDir: string | null = null
  private todoVersion: number = 0
  
  private constructor() {}
  
  // 单例模式
  static getInstance(): StorageManager {
    if (!StorageManager.instance) {
      StorageManager.instance = new StorageManager()
    }
    return StorageManager.instance
  }
  
  // 初始化存储：记录 filesDir，并初始化偏好存储作为兜底
  async init(context: common.UIAbilityContext): Promise<void> {
    try {
      // 记录应用文件目录（沙箱内）
      this.filesDir = context.filesDir
      // 初始化偏好存储
      this.preferencesStore = await preferences.getPreferences(context, this.STORE_NAME)
    } catch (error) {
      console.error('Failed to initialize storage manager:', error)
    }
  }
  
  // 获取计划的用户交互数据
  async getPlanInteractionData(planId: string): Promise<UserInteractionData> {
    if (!this.preferencesStore) {
      return this.getDefaultData()
    }
    
    try {
      const data = await this.preferencesStore.get(`plan_${planId}`, JSON.stringify(this.getDefaultData()))
      return JSON.parse(data as string) as UserInteractionData
    } catch (error) {
      console.error('Failed to get plan interaction data:', error)
      return this.getDefaultData()
    }
  }
  
  // 保存计划的用户交互数据
  async savePlanInteractionData(planId: string, data: UserInteractionData): Promise<void> {
    if (!this.preferencesStore) {
      console.error('Preferences store not initialized')
      return
    }
    
    try {
      await this.preferencesStore.put(`plan_${planId}`, JSON.stringify(data))
      await this.preferencesStore.flush()
    } catch (error) {
      console.error('Failed to save plan interaction data:', error)
    }
  }
  
  // 点赞操作
  async toggleLike(planId: string): Promise<UserInteractionData> {
    const data = await this.getPlanInteractionData(planId)
    
    if (data.isLiked) {
      data.likes = Math.max(0, data.likes - 1)
      data.isLiked = false
    } else {
      data.likes += 1
      data.isLiked = true
    }
    
    await this.savePlanInteractionData(planId, data)
    return data
  }
  
  // 收藏操作
  async toggleFavorite(planId: string): Promise<UserInteractionData> {
    const data = await this.getPlanInteractionData(planId)
    
    if (data.isFavorited) {
      data.favorites = Math.max(0, data.favorites - 1)
      data.isFavorited = false
    } else {
      data.favorites += 1
      data.isFavorited = true
    }
    
    await this.savePlanInteractionData(planId, data)
    return data
  }
  
  // 投币操作
  async addCoin(planId: string): Promise<UserInteractionData> {
    const data = await this.getPlanInteractionData(planId)
    data.coins += 1
    
    await this.savePlanInteractionData(planId, data)
    return data
  }

  // 标记是否已添加到日历
  async setAddedToCalendar(planId: string, added: boolean): Promise<UserInteractionData> {
    const data = await this.getPlanInteractionData(planId)
    data.addedToCalendar = added
    await this.savePlanInteractionData(planId, data)
    return data
  }
  
  // 获取收藏列表
  async getFavoritesList(): Promise<string[]> {
    if (!this.preferencesStore) {
      return []
    }
    
    try {
      const favoritesData = await this.preferencesStore.get('favorites_list', JSON.stringify([]))
      return JSON.parse(favoritesData as string)
    } catch (error) {
      console.error('Failed to get favorites list:', error)
      return []
    }
  }
  
  // 添加到收藏列表
  async addToFavoritesList(planId: string): Promise<void> {
    const favoritesList = await this.getFavoritesList()
    if (!favoritesList.includes(planId)) {
      favoritesList.push(planId)
      await this.saveFavoritesList(favoritesList)
    }
  }
  
  // 从收藏列表移除
  async removeFromFavoritesList(planId: string): Promise<void> {
    const favoritesList = await this.getFavoritesList()
    const index = favoritesList.indexOf(planId)
    if (index !== -1) {
      favoritesList.splice(index, 1)
      await this.saveFavoritesList(favoritesList)
    }
  }
  
  // 保存收藏列表
  private async saveFavoritesList(favoritesList: string[]): Promise<void> {
    if (!this.preferencesStore) {
      return
    }
    
    try {
      await this.preferencesStore.put('favorites_list', JSON.stringify(favoritesList))
      await this.preferencesStore.flush()
    } catch (error) {
      console.error('Failed to save favorites list:', error)
    }
  }
  
  // 组装待办 JSON 文件路径
  private getTodoFilePath(): string | null {
    return this.filesDir ? `${this.filesDir}/todo_list.json` : null
  }

  // 获取待办事项列表（优先 JSON 文件，兜底 preferences）
  async getTodoList(): Promise<TodoItem[]> {
    // 读取期间若有保存，重新读取，避免旧数据覆盖最新状态
    let version: number
    let todos: TodoItem[]
    do {
      version = this.todoVersion
      todos = await this.readTodoList()
    } while (version !== this.todoVersion)
    return todos
  }

  private async readTodoList(): Promise<TodoItem[]> {
    const filePath: string | null = this.getTodoFilePath()
    if (filePath) {
      try {
        const file: fs.File = await fs.open(filePath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE)
        try {
          const stat: fs.Stat = await fs.stat(file.fd)
          if (stat.size === 0) {
            await fs.write(file.fd, '[]')
            return []
          }
          const arr: ArrayBuffer = new ArrayBuffer(stat.size)
          const readOptions: ReadOptions = { offset: 0, length: stat.size }
          const readLen: number = await fs.read(file.fd, arr, readOptions)
          const text: string = buffer.from(arr, 0, readLen).toString()
          return JSON.parse(text || '[]') as TodoItem[]
        } finally {
          await fs.close(file)
        }
      } catch (error) {
        console.error('Failed to read todo list from file:', error)
      }
    }
    
    // 兜底：使用 preferences
    if (!this.preferencesStore) {
      return []
    }
    try {
      const todoData = await this.preferencesStore.get('todo_list', JSON.stringify([]))
      return JSON.parse(todoData as string) as TodoItem[]
    } catch (error) {
      console.error('Failed to get todo list:', error)
      return []
    }
  }
  
  // 保存待办事项列表（优先 JSON 文件，兜底 preferences）
  async saveTodoList(todoList: TodoItem[]): Promise<void> {
    this.todoVersion++
    const filePath = this.getTodoFilePath()
    if (filePath) {
      try {
        // 覆盖写入（先尝试删除旧文件以避免残留）
        try { fs.unlinkSync(filePath) } catch (_) {}
        const file = fs.openSync(filePath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE)
        fs.writeSync(file.fd, JSON.stringify(todoList))
        fs.closeSync(file)
        return
      } catch (error) {
        console.error('Failed to save todo list to file:', error)
      }
    }
    
    // 兜底：使用 preferences
    if (!this.preferencesStore) {
      console.error('Preferences store not initialized')
      return
    }
    
    try {
      await this.preferencesStore.put('todo_list', JSON.stringify(todoList))
      await this.preferencesStore.flush()
    } catch (error) {
      console.error('Failed to save todo list:', error)
    }
  }
  
  // 获取默认数据
  private getDefaultData(): UserInteractionData {
    return {
      likes: 0,
      favorites: 636, // 默认收藏数
      coins: 1, // 默认投币数
      isLiked: false,
      isFavorited: false,
      addedToCalendar: false
    }
  }
  
  // 清除所有数据（用于测试或重置）
  async clearAllData(): Promise<void> {
    if (!this.preferencesStore) {
      return
    }
    
    try {
      await this.preferencesStore.clear()
      await this.preferencesStore.flush()
    } catch (error) {
      console.error('Failed to clear all data:', error)
    }
  }
  
  // ==================== 碎片卡片相关方法 ====================
  
  // 获取碎片任务统计（同步）
  getFragmentStatsSync(): FragmentStats {
    if (!this.preferencesStore) {
      return { date: '', count: 0 }
    }
    
    try {
      const data = this.preferencesStore.getSync('fragment_stats', JSON.stringify({ date: '', count: 0 }))
      return JSON.parse(data as string) as FragmentStats
    } catch (error) {
      console.error('Failed to get fragment stats:', error)
      return { date: '', count: 0 }
    }
  }
  
  // 获取碎片任务配置列表（同步）
  getFragmentConfigsSync(): FragmentConfig[] {
    if (!this.preferencesStore) {
      return []
    }
    
    try {
      const data = this.preferencesStore.getSync('fragment_configs', JSON.stringify([]))
      return JSON.parse(data as string) as FragmentConfig[]
    } catch (error) {
      console.error('Failed to get fragment configs:', error)
      return []
    }
  }
  
  // 获取习惯统计（同步）
  getHabitStatsSync(): HabitStats {
    if (!this.preferencesStore) {
      return { currentStreak: 0, longestStreak: 0, totalDays: 0, lastCheckDate: '' }
    }
    
    try {
      const data = this.preferencesStore.getSync('habit_stats', JSON.stringify({
        currentStreak: 0,
        longestStreak: 0,
        totalDays: 0,
        lastCheckDate: ''
      }))
      return JSON.parse(data as string) as HabitStats
    } catch (error) {
      console.error('Failed to get habit stats:', error)
      return { currentStreak: 0, longestStreak: 0, totalDays: 0, lastCheckDate: '' }
    }
  }
  
  // 获取碎片任务统计
  async getFragmentStats(): Promise<FragmentStats> {
    if (!this.preferencesStore) {
      return { date: '', count: 0 }
    }
    
    try {
      const data = await this.preferencesStore.get('fragment_stats', JSON.stringify({ date: '', count: 0 }))
      return JSON.parse(data as string) as FragmentStats
    } catch (error) {
      console.error('Failed to get fragment stats:', error)
      return { date: '', count: 0 }
    }
  }
  
  // 保存碎片任务统计
  async saveFragmentStats(stats: FragmentStats): Promise<void> {
    if (!this.preferencesStore) {
      return
    }
    
    try {
      await this.preferencesStore.put('fragment_stats', JSON.stringify(stats))
      await this.preferencesStore.flush()
    } catch (error) {
      console.error('Failed to save fragment stats:', error)
    }
  }
  
  // 获取碎片任务配置列表
  async getFragmentConfigs(): Promise<FragmentConfig[]> {
    if (!this.preferencesStore) {
      return []
    }
    
    try {
      const data = await this.preferencesStore.get('fragment_configs', JSON.stringify([]))
      return JSON.parse(data as string) as FragmentConfig[]
    } catch (error) {
      console.error('Failed to get fragment configs:', error)
      return []
    }
  }
  
  // 保存碎片任务配置列表
  async saveFragmentConfigs(configs: FragmentConfig[]): Promise<void> {
    if (!this.preferencesStore) {
      return
    }
    
    try {
      await this.preferencesStore.put('fragment_configs', JSON.stringify(configs))
      await this.preferencesStore.flush()
    } catch (error) {
      console.error('Failed to save fragment configs:', error)
    }
  }
  
  // ==================== 习惯打卡相关方法 ====================
  
  // 获取习惯统计
  async getHabitStats(): Promise<HabitStats> {
    if (!this.preferencesStore) {
      return { currentStreak: 0, longestStreak: 0, totalDays: 0, lastCheckDate: '' }
    }
    
    try {
      const data = await this.preferencesStore.get('habit_stats', JSON.stringify({
        currentStreak: 0,
        longestStreak: 0,
        totalDays: 0,
        lastCheckDate: ''
      }))
      return JSON.parse(data as string) as HabitStats
    } catch (error) {
      console.error('Failed to get habit stats:', error)
      return { currentStreak: 0, longestStreak: 0, totalDays: 0, lastCheckDate: '' }
    }
  }
  
  // 保存习惯统计
  async saveHabitStats(stats: HabitStats): Promise<void> {
    if (!this.preferencesStore) {
      return
    }
    
    try {
      await this.preferencesStore.put('habit_stats', JSON.stringify(stats))
      await this.preferencesStore.flush()
    } catch (error) {
      console.error('Failed to save habit stats:', error)
    }
  }
  
  // 更新习惯打卡（增加一天）
  async updateHabitCheckin(): Promise<HabitStats> {
    const today = new Date().toISOString().split('T')[0]
    const stats = await this.getHabitStats()
    
    if (stats.lastCheckDate === today) {
      return stats
    }
    
    const yesterday = new Date()
    yesterday.setDate(yesterday.getDate() - 1)
    const yesterdayStr = yesterday.toISOString().split('T')[0]
    
    if (stats.lastCheckDate === yesterdayStr) {
      stats.currentStreak++
    } else {
      stats.currentStreak = 1
    }
    
    if (stats.currentStreak > stats.longestStreak) {
      stats.longestStreak = stats.currentStreak
    }
    
    stats.totalDays++
    stats.lastCheckDate = today
    
    await this.saveHabitStats(stats)
    return stats
  }
  
  // 获取勋章列表
  async getMedals(): Promise<Medal[]> {
    if (!this.preferencesStore) {
      return []
    }
    
    try {
      const data = await this.preferencesStore.get('medals', JSON.stringify([]))
      return JSON.parse(data as string) as Medal[]
    } catch (error) {
      console.error('Failed to get medals:', error)
      return []
    }
  }
  
  // 保存勋章列表
  async saveMedals(medals: Medal[]): Promise<void> {
    if (!this.preferencesStore) {
      return
    }
    
    try {
      await this.preferencesStore.put('medals', JSON.stringify(medals))
      await this.preferencesStore.flush()
    } catch (error) {
      console.error('Failed to save medals:', error)
    }
  }
  
  // 解锁勋章
  async unlockMedal(medalId: string): Promise<Medal | null> {
    const medals = await this.getMedals()
    const medal = medals.find(m => m.id === medalId)
    
    if (medal && !medal.unlocked) {
      medal.unlocked = true
      medal.unlockDate = new Date().toISOString().split('T')[0]
      await this.saveMedals(medals)
      return medal
    }
    
    return null
  }
  
  // ==================== 用户偏好设置 ====================
  
  // 获取用户偏好
  async getUserPreferences(): Promise<UserPreferencesData> {
    if (!this.preferencesStore) {
      return this.getDefaultPreferences()
    }
    
    try {
      const data = await this.preferencesStore.get('user_preferences', JSON.stringify(this.getDefaultPreferences()))
      return JSON.parse(data as string) as UserPreferencesData
    } catch (error) {
      console.error('Failed to get user preferences:', error)
      return this.getDefaultPreferences()
    }
  }
  
  // 保存用户偏好
  async saveUserPreferences(userPreferences: UserPreferencesData): Promise<void> {
    if (!this.preferencesStore) {
      return
    }

    try {
      const prefsData = new UserPreferencesData()
      prefsData.timePreference = userPreferences.timePreference
      prefsData.intensityLevel = userPreferences.intensityLevel
      prefsData.focusAreas = userPreferences.focusAreas
      prefsData.lastUpdated = new Date().toISOString()
      await this.preferencesStore.put('user_preferences', JSON.stringify(prefsData))
      await this.preferencesStore.flush()
      console.info('User preferences saved successfully')
    } catch (error) {
      console.error('Failed to save user preferences:', error)
    }
  }

  // 获取默认偏好
  private getDefaultPreferences(): UserPreferencesData {
    const defaults = new UserPreferencesData()
    defaults.timePreference = '上午'
    defaults.intensityLevel = '适中'
    defaults.focusAreas = []
    defaults.lastUpdated = ''
    return defaults
  }
}