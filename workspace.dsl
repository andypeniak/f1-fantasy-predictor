workspace "F1 Fantasy Predictor" "Модель C4 системи формування рекомендованих складів та DRS Boost для F1 Fantasy" {

    !impliedRelationships false

    model {
        // Особи: основні актори ЛР № 6
        user = person "Користувач" "Гравець F1 Fantasy. Підбирає склад без входу, а для збереження складу автентифікується" "Особа"
        engineer = person "Інженер даних" "Завантажує дані й правила гри, запускає оновлення моделей і прогнозів" "Особа"

        // Зовнішні системи: другорядний актор ЛР № 6 та джерела даних із QR-05 (ЛР № 1)
        auth = softwareSystem "Провайдер автентифікації" "Підтверджує особу за обліковими даними" "Зовнішня система"
        fastf1 = softwareSystem "FastF1" "Відкрите джерело даних практик і кваліфікацій" "Зовнішня система"
        jolpica = softwareSystem "Jolpica F1" "Відкрите джерело календаря, заявок і результатів Гран-Прі" "Зовнішня система"

        fpp = softwareSystem "F1 Fantasy Predictor" "Прогнозує результати Гран-Прі та зміни цін, формує рекомендовані склади з DRS Boost" "Розроблювана система" {
            web = container "Веб-застосунок" "Інтерфейс підбору складів, входу й запуску оновлень" "TypeScript, React (SPA)" "Браузер"
            api = container "Predictor API" "Підбирає та зберігає склади, автентифікує акторів, ставить завдання в чергу" "Python, FastAPI"
            queue = container "Черга завдань" "Завдання, їхній стан і результат" "Redis, RQ" "Черга"
            db = container "База даних f1_fantasy" "15 таблиць ЛР № 4: дані гри, моделі, прогнози, склади" "MySQL 8.4" "База даних"
            store = container "Сховище моделей" "Файли навчених моделей" "Файлова система" "Файлове сховище"

            worker = container "Обробник моделей і даних" "Завантажує дані, навчає й оцінює моделі, оновлює прогнози" "Python, RQ, scikit-learn" {
                group "Вхідний шар" {
                    taskIn = component "Приймач завдань" "Отримує завдання з черги, викликає сценарій, записує результат" "RQ worker"
                }
                group "Шар застосунку й домену" {
                    dataSvc = component "Сервіс завантаження даних" "Перевіряє й зберігає дані та правила (UC-06, UC-07)" "Python-модуль, pydantic"
                    modelMgr = component "Керування моделями" "Сценарії оновлення моделей і прогнозів (UC-08, UC-10)" "Python-модуль"
                    qualitySvc = component "Сервіс оцінки якості" "Обчислює метрики й перевіряє пороги (UC-09)" "Python-модуль"
                    forecastSvc = component "Сервіс прогнозування" "Оновлює прогнози на найближчий Гран-Прі (UC-10)" "Python-модуль"
                    strategies = component "Стратегії моделей" "Алгоритми прогнозу результатів і зміни цін (патерн Strategy)" "scikit-learn, NumPy"
                }
                group "Шар інфраструктури" {
                    sourceAdapters = component "Адаптери джерел даних" "Зводять відповіді FastF1 і Jolpica F1 до єдиного формату (патерн Adapter)" "fastf1, httpx"
                    gameRepos = component "Репозиторії даних гри" "Гран-Прі, правила та прогнози (патерн Repository)" "SQLAlchemy"
                    modelRepo = component "Репозиторій моделей" "Запис моделі з метриками та її файл (патерн Repository)" "SQLAlchemy, joblib"
                }
            }
        }

        // Рівень 1: системний контекст, без технологій
        user -> fpp "Запитує рекомендовані склади, зберігає обраний склад"
        engineer -> fpp "Завантажує дані й правила, запускає оновлення моделей і прогнозів"
        fpp -> auth "Переадресовує на вхід, отримує підтвердження особи та email"
        fpp -> fastf1 "Отримує дані завершених сесій"
        fpp -> jolpica "Отримує календар, заявки й результати"

        // Рівень 2: контейнери
        user -> web "Підбирає та зберігає склади" "HTTPS"
        engineer -> web "Завантажує дані, запускає оновлення" "HTTPS"
        web -> auth "Переадресовує актора на вхід" "OIDC/HTTPS"
        web -> api "Надсилає запити й команди" "JSON/HTTPS"
        api -> auth "Обмінює код входу на дані особи" "OIDC/HTTPS"
        api -> db "Читає прогнози й правила, зберігає склади" "SQL/TCP"
        api -> queue "Ставить завдання, читає їхній стан" "Redis/TCP" "Асинхронний"
        worker -> queue "Забирає завдання, записує результат" "Redis/TCP" "Асинхронний"
        worker -> db "Читає дані, зберігає моделі й прогнози" "SQL/TCP"
        worker -> store "Зберігає й завантажує файли моделей" "Файловий доступ"
        worker -> fastf1 "Отримує дані завершених сесій" "HTTPS"
        worker -> jolpica "Отримує календар, заявки й результати" "JSON/HTTPS"

        // Рівень 3: компоненти контейнера «Обробник моделей і даних»
        taskIn -> queue "Забирає завдання, записує результат" "Redis/TCP" "Асинхронний"
        taskIn -> dataSvc "Передає завдання UC-06, UC-07"
        taskIn -> modelMgr "Передає завдання UC-08, UC-10"
        dataSvc -> sourceAdapters "Запитує дані сесій"
        dataSvc -> gameRepos "Зберігає перевірені дані й правила"
        modelMgr -> qualitySvc "Передає моделі на оцінку"
        modelMgr -> forecastSvc "Запускає прогнозування"
        modelMgr -> strategies "Навчає кандидатів"
        modelMgr -> gameRepos "Читає проведені Гран-Прі"
        modelMgr -> modelRepo "Читає поточні, зберігає прийняті моделі"
        qualitySvc -> strategies "Оцінює на тестовій вибірці"
        forecastSvc -> strategies "Обчислює прогнози"
        forecastSvc -> gameRepos "Читає правила, зберігає прогнози"
        sourceAdapters -> fastf1 "Отримує дані завершених сесій" "HTTPS"
        sourceAdapters -> jolpica "Отримує календар, заявки й результати" "JSON/HTTPS"
        gameRepos -> db "Читає й записує дані гри" "SQL/TCP"
        modelRepo -> db "Читає й записує моделі та метрики" "SQL/TCP"
        modelRepo -> store "Зберігає й завантажує файли моделей" "Файловий доступ"

        // Розгортання
        prod = deploymentEnvironment "Production" {
            deploymentNode "Пристрій актора" "" "ПК або смартфон" {
                deploymentNode "Веб-браузер" "" "Chrome, Safari, Firefox або Edge" {
                    webInst = containerInstance web
                }
            }
            deploymentNode "Хмарний провайдер" "" "Дата-центр у ЄС" {
                deploymentNode "Віртуальний сервер" "" "Ubuntu Server 24.04 LTS, Docker Engine" {
                    proxy = infrastructureNode "Зворотний проксі" "Завершує TLS, роздає файли SPA, передає запити до API" "nginx"
                    apiInst = containerInstance api
                    queueInst = containerInstance queue
                    deploymentNode "Процеси обробника" "Окремо для термінових завдань і для навчання" "Docker, ліміт процесора" "" 2 {
                        workerInst = containerInstance worker
                    }
                    deploymentNode "СКБД" "" "MySQL 8.4 Community Server" {
                        dbInst = containerInstance db
                    }
                    deploymentNode "Постійний том" "" "Docker volume, SSD" {
                        storeInst = containerInstance store
                    }
                }
                backup = infrastructureNode "Сховище резервних копій" "Щоденні копії БД і файлів моделей" "Об'єктне сховище"
            }
            webInst -> proxy "Завантажує SPA, надсилає запити" "HTTPS, порт 443"
            proxy -> apiInst "Передає запити до API" "HTTP, порт 8000"
            dbInst -> backup "Щоденна резервна копія" "HTTPS"
            storeInst -> backup "Щоденна резервна копія" "HTTPS"
        }
    }

    views {
        systemContext fpp "Context" "DRS Boost – множник очок одного пілота складу" {
            title "Діаграма системного контексту: F1 Fantasy Predictor"
            include *
            autoLayout lr 290 50
        }

        container fpp "Containers" "API – програмний інтерфейс; SPA – односторінковий застосунок; OIDC – OpenID Connect; RQ – Redis Queue" {
            title "Діаграма контейнерів: F1 Fantasy Predictor"
            include *
        }

        component worker "Components" "UC – прецедент ЛР № 6; RQ – Redis Queue" {
            title "Діаграма компонентів: Обробник моделей і даних"
            include *
        }

        dynamic fpp "UC08" "API – програмний інтерфейс; SPA – односторінковий застосунок; RQ – Redis Queue" {
            title "Динамічна діаграма: UC-08 «Оновити моделі», успішний сценарій"
            engineer -> web "Запускає оновлення моделей"
            web -> api "Надсилає команду оновлення"
            api -> queue "Ставить завдання «Оновити моделі»"
            worker -> queue "Забирає завдання"
            worker -> db "Читає моделі та дані Гран-Прі"
            worker -> store "Завантажує файли моделей"
            worker -> store "Зберігає файли прийнятих моделей"
            worker -> db "Зберігає моделі та метрики"
            worker -> db "Зберігає прогнози (UC-10)"
            worker -> queue "Записує результат завдання"
            web -> api "Запитує стан завдання"
            api -> queue "Читає результат завдання"
        }

        deployment fpp prod "Deployment" "TLS – захист транспортного рівня; SPA – односторінковий застосунок; СКБД – система керування БД" {
            title "Діаграма розгортання: F1 Fantasy Predictor, середовище Production"
            include *
            // Запити браузера фактично проходять через зворотний проксі
            exclude relationship==webInst->apiInst
        }

        properties {
            "structurizr.metadata" "false"
        }

        terminology {
            person "Особа"
            softwareSystem "Програмна система"
            container "Контейнер"
            component "Компонент"
            deploymentNode "Вузол розгортання"
            infrastructureNode "Інфраструктурний вузол"
            relationship "Зв'язок"
        }

        styles {
            element "Element" {
                fontSize 32
                width 480
                height 290
            }
            element "Особа" {
                shape Person
                background #08427b
                color #ffffff
                height 410
            }
            element "Розроблювана система" {
                background #1168bd
                color #ffffff
            }
            element "Зовнішня система" {
                background #6b6b6b
                color #ffffff
            }
            element "Container" {
                background #2b78c2
                color #ffffff
            }
            element "Браузер" {
                shape WebBrowser
            }
            element "База даних" {
                shape Cylinder
            }
            element "Черга" {
                shape Pipe
            }
            element "Файлове сховище" {
                shape Folder
            }
            element "Component" {
                background #b7d6f4
                color #000000
            }
            element "Infrastructure Node" {
                background #e5e5e5
                color #000000
            }
            relationship "Relationship" {
                color #444444
                fontSize 29
                width 280
                style dashed
            }
            relationship "Асинхронний" {
                color #b85c00
                style dotted
            }
        }
    }
}
