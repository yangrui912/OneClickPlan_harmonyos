import { Constants } from '../common/Constants'
import { BottomNavigation } from '../components/CommonComponents'
import { StorageManager } from '../common/StorageManager'
import { TodoItem } from '../common/Types'
import router from '@ohos.router'
import { common } from '@kit.AbilityKit'

@Entry
@Component
struct PlanPage {
  @State currentTab: number = 0 // 计划页面
  @State todoList: TodoItem[] = []
  @State todosLoaded: boolean = false
  @State newTodoText: string = ''
  @State showAddDialog: boolean = false
  private storageManager: StorageManager = StorageManager.getInstance()
  
  async aboutToAppear() {
    try {
      // 初始化存储管理器
      const context = getContext(this) as common.UIAbilityContext
      await this.storageManager.init(context)
      
      // 加载待办事项数据
      await this.loadTodoList()
    } catch (error) {
      console.error('Failed to initialize PlanPage:', error)
    }
  }
  
  async onPageHide() {
    // 加载完成前离开页面时，避免用空列表覆盖已有待办
    if (this.todosLoaded) {
      await this.saveTodoList()
    }
  }
  
  async loadTodoList() {
    try {
      const savedTodos = await this.storageManager.getTodoList()
      if (savedTodos && savedTodos.length > 0) {
        this.todoList = savedTodos
      }
      this.todosLoaded = true
    } catch (error) {
      console.error('Failed to load todo list:', error)
    }
  }
  
  async saveTodoList() {
    try {
      await this.storageManager.saveTodoList(this.todoList)
    } catch (error) {
      console.error('Failed to save todo list:', error)
    }
  }
  
  onTabChange(tab: number): void {
    this.currentTab = tab
    try {
      if (tab === 1) {
        router.replaceUrl({ url: 'pages/HomePage' }, router.RouterMode.Single)
      } else if (tab === 2) {
        router.replaceUrl({ url: 'pages/ProfilePage' }, router.RouterMode.Single)
      } else if (tab === 3) {
        router.replaceUrl({ url: 'pages/InnovationPage' }, router.RouterMode.Single)
      }
    } catch (error) {
      console.error('Navigation error:', error)
    }
  }
  
  onAddClick(): void {
    try {
      router.pushUrl({ url: 'pages/AddPlanPage' }, router.RouterMode.Single)
    } catch (error) {
      console.error('Navigation error:', error)
    }
  }
  
  async addTodo(): Promise<void> {
    if (this.newTodoText.trim() !== '') {
      const newTodo: TodoItem = {
        id: Date.now().toString(),
        content: this.newTodoText.trim(),
        completed: false,
        createTime: new Date().toLocaleString()
      }
      this.todoList.push(newTodo)
      this.newTodoText = ''
      
      // 保存到持久化存储
      await this.saveTodoList()
    }
  }
  
  async toggleTodo(id: string): Promise<void> {
    const index = this.todoList.findIndex(todo => todo.id === id)
    if (index !== -1) {
      this.todoList[index].completed = !this.todoList[index].completed
      
      // 保存到持久化存储
      await this.saveTodoList()
      
      if (this.todoList[index].completed) {
        // 显示完成提示
        AlertDialog.show({
          title: '恭喜！',
          message: '非常棒，完成了这项任务！',
          primaryButton: {
            value: '确定',
            action: () => {}
          }
        })
      }
    }
  }
  
  async deleteTodo(id: string): Promise<void> {
    const index = this.todoList.findIndex(todo => todo.id === id)
    if (index !== -1) {
      this.todoList.splice(index, 1)
      
      // 保存到持久化存储
      await this.saveTodoList()
    }
  }
  
  showAddTodoDialog(): void {
    this.showAddDialog = true
  }
  
  build() {
    Column() {
      // 顶部状态栏占位
      Row()
        .width('100%')
        .height(24)
        .backgroundColor(Color.Transparent)
      
      // 头部区域
      Row() {
        Text('计划')
          .fontSize(Constants.FONT_SIZE_MEDIUM)
          .fontWeight(FontWeight.Bold)
          .fontColor(Constants.TEXT_PRIMARY)
          .margin({ bottom: 8 })
        
        Blank()
        
        Text('再过两个日就更')
          .fontSize(Constants.FONT_SIZE_TINY)
          .fontColor(Constants.TEXT_SECONDARY)
      }
      .width('100%')
      .height(Constants.HEADER_HEIGHT)
      .padding({ left: 16, right: 16 })
      .backgroundColor(Color.White)
      .expandSafeArea()
      
      // 主要内容区域
      Column() {
        // 今日待办标题和添加按钮
        Row() {
          Text('今日待办')
            .fontSize(Constants.FONT_SIZE_LARGE)
            .fontWeight(FontWeight.Bold)
            .fontColor(Constants.TEXT_PRIMARY)
          
          Blank()
          
          Button('+ 添加')
            .fontSize(Constants.FONT_SIZE_SMALL)
            .fontColor(Constants.PRIMARY_COLOR)
            .backgroundColor(Color.Transparent)
            .border({ width: 1, color: Constants.PRIMARY_COLOR })
            .borderRadius(16)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .enabled(this.todosLoaded)
            .onClick(() => this.showAddTodoDialog())
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 16 })
        .backgroundColor(Color.White)
        
        // 待办列表
        if (this.todoList.length > 0) {
          Scroll() {
            Column() {
              ForEach(this.todoList, (todo: TodoItem) => {
                Row() {
                  // 复选框
                  Stack() {
                    if (todo.completed) {
                      Image($r('app.media.ic_check'))
                        .width(16)
                        .height(16)
                        .fillColor(Color.White)
                    }
                  }
                  .width(24)
                  .height(24)
                  .backgroundColor(todo.completed ? Constants.PRIMARY_COLOR : Color.Transparent)
                  .border({ width: 2, color: Constants.PRIMARY_COLOR })
                  .borderRadius(12)
                  .alignContent(Alignment.Center)
                  .onClick(() => this.toggleTodo(todo.id))
                  
                  // 待办内容
                  Column() {
                    Text(todo.content)
                      .fontSize(Constants.FONT_SIZE_MEDIUM)
                      .fontColor(todo.completed ? Constants.TEXT_SECONDARY : Constants.TEXT_PRIMARY)
                      .decoration({
                        type: todo.completed ? TextDecorationType.LineThrough : TextDecorationType.None
                      })
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    
                    Text(todo.createTime)
                      .fontSize(Constants.FONT_SIZE_TINY)
                      .fontColor(Constants.TEXT_SECONDARY)
                      .margin({ top: 4 })
                  }
                  .layoutWeight(1)
                  .margin({ left: 12, right: 12 })
                  .alignItems(HorizontalAlign.Start)
                  
                  // 删除按钮
                  Image($r('app.media.ic_delete'))
                    .width(20)
                    .height(20)
                    .fillColor('#FF6B6B')
                    .onClick(() => this.deleteTodo(todo.id))
                }
                .width('100%')
                .padding(16)
                .backgroundColor(Color.White)
                .borderRadius(12)
                .margin({ bottom: 8 })
                .shadow({ radius: 2, color: '#00000010', offsetX: 0, offsetY: 1 })
              })
            }
            .padding({ left: 16, right: 16 })
          }
          .layoutWeight(1)
        } else {
          // 空状态
          Column() {
            Image($r('app.media.ic_empty'))
              .width(120)
              .height(120)
              .margin({ bottom: 16 })
            
            Text('暂无待办事项')
              .fontSize(Constants.FONT_SIZE_MEDIUM)
              .fontColor(Constants.TEXT_SECONDARY)
              .margin({ bottom: 8 })
            
            Text('点击上方"+ 添加"按钮创建你的第一个待办')
              .fontSize(Constants.FONT_SIZE_SMALL)
              .fontColor(Constants.TEXT_SECONDARY)
              .textAlign(TextAlign.Center)
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .padding({ left: 20, right: 20 })
        }
      }
      .layoutWeight(1)
      .backgroundColor(Constants.SECONDARY_COLOR)
      
      // 底部导航栏
      BottomNavigation({
        currentTab: 0, // 计划页面
        onTabChange: (index: number): void => this.onTabChange(index),
        onAddClick: (): void => this.onAddClick()
      })
      
      // 添加待办对话框
      if (this.showAddDialog) {
        Stack() {
          Column() {
            Text('添加待办')
              .fontSize(Constants.FONT_SIZE_LARGE)
              .fontWeight(FontWeight.Bold)
              .fontColor(Constants.TEXT_PRIMARY)
              .margin({ bottom: 20 })
            
            TextInput({ placeholder: '请输入待办事项内容' })
              .width('100%')
              .height(50)
              .backgroundColor('#F5F5F5')
              .borderRadius(8)
              .padding({ left: 16, right: 16 })
              .onChange((value: string) => {
                this.newTodoText = value
              })
              .margin({ bottom: 20 })
            
            Row() {
              Button('取消')
                .width('45%')
                .height(40)
                .backgroundColor('#F5F5F5')
                .fontColor(Constants.TEXT_PRIMARY)
                .borderRadius(20)
                .onClick(() => {
                  this.showAddDialog = false
                  this.newTodoText = ''
                })
              
              Button('确定')
                .width('45%')
                .height(40)
                .backgroundColor(Constants.PRIMARY_COLOR)
                .fontColor(Color.White)
                .borderRadius(20)
                .onClick(() => {
                  this.addTodo()
                  this.showAddDialog = false
                })
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)
          }
          .width('80%')
          .padding(20)
          .backgroundColor(Color.White)
          .borderRadius(12)
          .shadow({ radius: 10, color: '#00000030', offsetX: 0, offsetY: 4 })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#80000000')
        .alignContent(Alignment.Center)
        .onClick(() => {
          this.showAddDialog = false
          this.newTodoText = ''
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Constants.SECONDARY_COLOR)
  }
}
